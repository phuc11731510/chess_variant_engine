#include <iostream>
#include <string>
#include <vector>
#include <iomanip>
#include <sstream>
#include <cassert>

#include "bitboard.h"
#include "endgame.h"
#include "position.h"
#include "psqt.h"
#include "search.h"
#include "syzygy/tbprobe.h"
#include "thread.h"
#include "tt.h"
#include "uci.h"
#include "piece.h"
#include "variant.h"
#include "xboard.h"
#include "movegen.h"
#include "chess/board.h"
#include "chess/position.h"
#include "chess/gamestate.h"
#include "chess/encoder.h"
#include "trainingdata/trainingdata_v1.h"
#include "trainingdata/writer.h"
#include "selfplay/training_extract.h"
#include "selfplay/selfplay_game.h"
#include "selfplay/selfplay_driver.h"
#include <cstring>
#include <cstdlib>
#include <fstream>
#include <cstdio>
#include <cmath>
#include <thread>
#include <atomic>
#include <mutex>
#include <deque>
#include <cstring>
#include <chrono>
#include <memory>
#include <map>
#include <functional>
#include <algorithm>
#include "search/classic/search.h"
#include "search/classic/params.h"
#include "neural/backend.h"
#include "neural/shared_params.h"
#include "neural/onnx_backend.h"
#include "neural/zero_heap_cache.h"
#include "utils/random.h"
#include "chess/callbacks.h"
#include "app/uci_nn_engine.h"
#include "app/variant_setup.h"
#include "app/backend_factory.h"
#include "app/uci_coords.h"
#include "app/search_opts.h"
#include "app/search_support.h"

using namespace Stockfish;

// q in [-1,1] (side-to-move win-loss) -> UCI centipawns (lc0 logistic mapping).
static int QToCp(float q) {
    q = std::max(-0.9999f, std::min(0.9999f, q));
    double cp = 111.714640912 * std::tan(1.5620688421 * static_cast<double>(q));
    cp = std::max(-12000.0, std::min(12000.0, cp));
    return static_cast<int>(std::lround(cp));
}
// q (win-loss) + d (draw) -> WDL permille (w+d+l == 1000), side-to-move POV.
static void WdlPermille(float q, float d, int& w, int& dr, int& l) {
    float ww = (q + 1.0f - d) / 2.0f, ll = (1.0f - d - q) / 2.0f, dd = d;
    ww = std::max(0.0f, std::min(1.0f, ww));
    ll = std::max(0.0f, std::min(1.0f, ll));
    dd = std::max(0.0f, std::min(1.0f, dd));
    float s = ww + dd + ll;
    if (s <= 1e-6f) { w = 0; dr = 1000; l = 0; return; }
    w = static_cast<int>(std::lround(ww / s * 1000.0f));
    l = static_cast<int>(std::lround(ll / s * 1000.0f));
    dr = 1000 - w - l;
}

// Real UciResponder: forwards lc0's periodic search stats as UCI `info` lines
// (scalars only; the PV is added by our own final info, computed when the tree
// is stable). Runs on lc0's thread; output is serialized by the engine's Send.
class UciInfoResponder : public lczero::UciResponder {
public:
    explicit UciInfoResponder(std::function<void(const std::string&)> send)
        : send_(std::move(send)) {}
    void OutputBestMove(lczero::BestMoveInfo*) override {}   // we emit bestmove ourselves
    void OutputThinkingInfo(std::vector<lczero::ThinkingInfo>* infos) override {
        for (const auto& ti : *infos) {
            std::ostringstream os;
            os << "info";
            if (ti.depth >= 0)    os << " depth " << ti.depth;
            if (ti.seldepth >= 0) os << " seldepth " << ti.seldepth;
            if (ti.multipv >= 0)  os << " multipv " << ti.multipv;
            if (ti.score)         os << " score cp " << *ti.score;
            if (ti.wdl)           os << " wdl " << ti.wdl->w << " " << ti.wdl->d << " " << ti.wdl->l;
            if (ti.nodes >= 0)    os << " nodes " << ti.nodes;
            if (ti.nps >= 0)      os << " nps " << ti.nps;
            if (ti.time >= 0)     os << " time " << ti.time;
            if (ti.hashfull >= 0) os << " hashfull " << ti.hashfull;
            send_(os.str());
        }
    }
private:
    std::function<void(const std::string&)> send_;
};

// UCI engine state machine. One search runs on a worker thread (U1.8a) so the
// main thread keeps reading stdin and can deliver `stop`/`quit` immediately.
class UciNnEngine {
public:
    UciNnEngine(std::string weights, std::string provider, int fixed_batch)
        : weights_(std::move(weights)), provider_(std::move(provider)), fixed_batch_(fixed_batch) {
        tree_ = std::make_unique<lczero::classic::NodeTree>();
        tree_->ResetToPosition(kUciStartFen, {});
    }
    ~UciNnEngine() { StopSearch(); }

    void Loop() {
        std::string line;
        while (std::getline(std::cin, line)) {
            if (HandleLine(line)) break;           // quit -> leave the loop
        }
    }

    // Process ONE UCI line. Returns true iff the engine should quit. Shared by the
    // desktop stdin Loop() above AND the Android FFI bridge (fz_send -> HandleLine).
    bool HandleLine(const std::string& line) {
            ReapIfDone();
            std::istringstream is(line);
            std::string cmd;
            if (!(is >> cmd)) return false;        // blank line -> ignore (robustness)
            if (cmd == "uci") {
                HandleUci();
            } else if (cmd == "isready") {
                EnsureBackend();                   // sync: only ready AFTER (re)build
                Send("readyok");
            } else if (cmd == "setoption") {
                HandleSetOption(is);
            } else if (cmd == "ucinewgame") {
                StopSearch();
                tree_ = std::make_unique<lczero::classic::NodeTree>();  // free old tree (U1.8c)
                tree_->ResetToPosition(kUciStartFen, {});
                current_startfen_.clear(); current_moves_.clear();
            } else if (cmd == "position") {
                StopSearch();
                HandlePosition(is);
            } else if (cmd == "go") {
                HandleGo(is);
            } else if (cmd == "stop") {
                StopSearch();                      // emits bestmove (U1.8a)
            } else if (cmd == "ponderhit") {
                // Predicted move was played: finalize the ponder search now
                // (basic ponder — returns the move found while pondering).
                StopSearch();
            } else if (cmd == "d") {
                // Fairy-Stockfish debug command: dump the current position (board
                // art + "Fen: ..." + Key/Checkers) in REAL coordinates.
                if (tree_) {
                    std::cout << tree_->GetPositionHistory().Last().GetBoard().GetRawPosition()
                              << std::endl;
                } else {
                    std::cout << "info string no position set (send 'position ...' first)"
                              << std::endl;
                }
            } else if (cmd == "legalmoves") {
                // GUI helper: liệt kê TẤT CẢ nước hợp lệ ở thế hiện tại, MỘT dòng,
                // UCI toạ-độ-thật. Hiệu năng: movegen native (không brute-force) +
                // một buffer std::string đã reserve + một lần Send (không flush
                // từng token, không std::endl). movegen mới là chi phí chính.
                if (tree_) {
                    const auto& board = tree_->GetPositionHistory().Last().GetBoard();
                    const bool black = tree_->IsBlackToMove();
                    const lczero::MoveList moves = board.GenerateLegalMoves();
                    std::string line;
                    line.reserve(moves.size() * 8 + 16);   // ~ "e10i6h " mỗi nước
                    line += "legalmoves";
                    for (const lczero::Move& m : moves) {
                        line += ' ';
                        line += CanonicalMoveToUci(m, black);
                    }
                    Send(line);
                } else {
                    Send("legalmoves");
                }
            } else if (cmd == "result") {
                // GUI helper: kết quả ván ở thế hiện tại.
                const char* r = "undecided";
                if (tree_) {
                    switch (tree_->GetPositionHistory().ComputeGameResult()) {
                        case lczero::GameResult::WHITE_WON: r = "white"; break;
                        case lczero::GameResult::BLACK_WON: r = "black"; break;
                        case lczero::GameResult::DRAW:      r = "draw";  break;
                        default: break;  // UNDECIDED -> "undecided"
                    }
                }
                Send(std::string("result ") + r);
            } else if (cmd == "fen") {
                // GUI helper: FEN sạch một dòng (toạ độ thật) để GUI vẽ bàn cờ,
                // khỏi phải parse tranh ASCII của lệnh `d`.
                if (tree_) {
                    Send("fen " + tree_->GetPositionHistory().Last()
                                      .GetBoard().GetRawPosition().fen());
                } else {
                    Send("info string no position set (send 'position ...' first)");
                }
            } else if (cmd == "nneval") {
                // Gỡ lỗi / đo mạng: giá trị THÔ của mạng (một lần chạy, không tìm
                // kiếm) cho bên đi ở thế hiện tại, với đúng lịch sử đã đặt.
                // "nneval q <Thắng-Thua> d <Hoà>". `go nodes 1` không thay được:
                // tìm kiếm chạy lố vài lượt và báo điểm nước con.
                // "nneval policy": thêm " m <số nửa nước còn lại> policy <nước> <P> ..." = prior THÔ của
                // mạng cho mọi nước hợp lệ (sau PolicySoftmaxTemp, không nhiễu), nhiều nhất trước.
                std::string arg;
                const bool with_policy = (is >> arg) && arg == "policy";
                if (searching_.load() || !tree_ || !EnsureBackend()) {
                    Send("nneval none");
                } else {
                    const auto& hist = tree_->GetPositionHistory();
                    const lczero::MoveList legal = hist.Last().GetBoard().GenerateLegalMoves();
                    lczero::EvalResult r{};
                    r.p.resize(legal.size());
                    auto comp = backend_->CreateComputation();
                    comp->AddInput(lczero::EvalPosition{
                                       &hist, std::span<const lczero::Move>(legal.begin(), legal.size())},
                                   r.AsPtr());
                    comp->ComputeBlocking();
                    std::ostringstream os;
                    os << "nneval q " << r.q << " d " << r.d;
                    if (with_policy) {
                        const bool black = tree_->IsBlackToMove();
                        std::vector<size_t> order(legal.size());
                        for (size_t j = 0; j < order.size(); ++j) order[j] = j;
                        std::stable_sort(order.begin(), order.end(), [&](size_t a, size_t b) { return r.p[a] > r.p[b]; });
                        os << " m " << r.m << " policy";
                        os << std::fixed << std::setprecision(5);
                        for (size_t j : order) os << ' ' << CanonicalMoveToUci(legal[j], black) << ' ' << r.p[j];
                    }
                    Send(os.str());
                }
            } else if (cmd == "tree") {
                HandleTree(is);
            } else if (cmd == "debug" || cmd == "register") {
                // Accept & ignore (robustness).
            } else if (cmd == "quit") {
                AbortSearch();
                return true;
            }
            // Unknown commands are ignored per the UCI spec.
        return false;
    }

    // FFI bridge (Android): turn Send() into a queue producer instead of stdout,
    // and let the host drain lines one at a time.
    void EnableQueueMode() { queue_mode_ = true; }
    // Tests only (fz_create_with_backend): search with `b` instead of building a
    // backend from WeightsFile/Provider. The options parser is still built by
    // EnsureBackend() as usual.
    void InjectBackend(std::unique_ptr<lczero::Backend> b) {
        backend_ = std::move(b);
        injected_backend_ = true;
        backend_dirty_ = true;
    }
    bool PopOutput(std::string& out) {
        std::lock_guard<std::mutex> lk(io_mu_);
        if (out_q_.empty()) return false;
        out = std::move(out_q_.front());
        out_q_.pop_front();
        return true;
    }

private:
    void Send(const std::string& s) {
        std::lock_guard<std::mutex> lk(io_mu_);
        if (queue_mode_) { out_q_.push_back(s); return; }   // FFI: buffer for fz_poll
        std::cout << s << "\n" << std::flush;
    }

    void HandleUci() {
        Send("id name FairyZero (10x10 MCTS+NN)");
        Send("id author FairyZero");
        Send("option name WeightsFile type string default " + weights_);
        Send("option name Visits type spin default 800 min 1 max 100000000");
        Send("option name Provider type combo default cpu var cpu var xnnpack var nnapi var nnapi-fp16 var gpu var dual var cuda var dml");
        Send("option name GpuWeightsFile type string default <empty>");   // Provider dual: the .tflite (WeightsFile = .onnx)
        Send("option name FixedBatch type spin default 16 min 1 max 1024");
        Send("option name Threads type spin default 1 min 1 max 256");
        Send("option name BackendThreads type spin default 1 min 1 max 256");
        Send("option name PolicySoftmaxTemp type string default 1.359");
        Send("option name MoveOverheadMs type spin default 30 min 0 max 10000");
        Send("option name MultiPV type spin default 1 min 1 max 64");
        Send("option name Ponder type check default false");
        Send("option name Temperature type spin default 0 min 0 max 10000");   // permille; difficulty
        Send("option name TempCutoffPly type spin default 0 min 0 max 1000");   // temp only first N plies (0=always)
        Send("option name TempEloCutoff type string default 0");                // with Temperature: never draw a move more than this many Elo below the most visited (0 = off)
        Send("option name ReuseTree type check default true");                  // keep MCTS tree across moves
        Send("option name RootStats type check default false");                 // after each search: `info string stat` per root move (N, P, Q)
        Send("option name DepthStats type check default false");                // after each search: `info string depthstats` (how deep the playouts went)
        // Plus any lc0 search param by its native name (T8.3 passthrough), e.g.:
        // setoption name cpuct value 2.0 ; setoption name draw-score value -0.2
        Send("uciok");
    }

    // setoption name <Name> [value <Val>]
    void HandleSetOption(std::istringstream& is) {
        std::string tok, name, value;
        bool in_value = false;
        while (is >> tok) {
            if (tok == "name") continue;
            if (tok == "value") { in_value = true; continue; }
            if (in_value) value += (value.empty() ? "" : " ") + tok;
            else name += (name.empty() ? "" : " ") + tok;
        }
        auto to_int = [&](int def) { try { return std::stoi(value); } catch (...) { return def; } };
        if (name == "WeightsFile") { if (!value.empty()) { weights_ = value; backend_dirty_ = true; } }
        else if (name == "Provider") { if (!value.empty()) { provider_ = value; backend_dirty_ = true; } }
        else if (name == "GpuWeightsFile") { gpu_weights_ = value == "<empty>" ? "" : value; backend_dirty_ = true; }
        else if (name == "FixedBatch") { fixed_batch_ = to_int(fixed_batch_); backend_dirty_ = true; }
        else if (name == "BackendThreads") { backend_threads_ = to_int(backend_threads_); backend_dirty_ = true; }
        else if (name == "PolicySoftmaxTemp") { try { policy_temp_ = std::stof(value); backend_dirty_ = true; } catch (...) {} }
        else if (name == "Visits") { default_visits_ = to_int(default_visits_); }
        else if (name == "Threads") { search_threads_ = std::max(1, to_int(search_threads_)); }
        else if (name == "MoveOverheadMs") { move_overhead_ms_ = std::max(0, to_int(move_overhead_ms_)); }
        else if (name == "MultiPV") { multipv_ = std::max(1, to_int(multipv_)); }
        else if (name == "Ponder") { /* accepted; ponder activated via `go ponder` */ }
        else if (name == "Temperature") { temperature_ = std::max(0, to_int(temperature_)); }
        else if (name == "TempCutoffPly") { temp_cutoff_ply_ = std::max(0, to_int(temp_cutoff_ply_)); }
        else if (name == "TempEloCutoff") { try { temp_elo_cutoff_ = std::max(0.0f, std::stof(value)); } catch (...) {} }
        else if (name == "ReuseTree") { reuse_tree_ = (value == "true" || value == "1"); }
        else if (name == "RootStats") { root_stats_ = (value == "true" || value == "1"); }
        else if (name == "DepthStats") { depth_stats_ = (value == "true" || value == "1"); }
        else if (!name.empty()) {   // lc0 search-param passthrough (applied at `go`)
            search_opts_[name] = value;
            // Read when the backend/cache is built, not by the search: rebuild.
            if (name == "nn-cache-size" || name == "nn-cache-compact" || name == "policy-softmax-temp")
                backend_dirty_ = true;
        }
        // Unknown / unmatched names are silently ignored at `go` (robustness).
    }

    // position [startpos | fen <FEN...>] [moves <m1> <m2> ...]
    void HandlePosition(std::istringstream& is) {
        std::string tok;
        if (!(is >> tok)) return;
        std::string fen;
        if (tok == "startpos") {
            fen = kUciStartFen;
            is >> tok;                              // consume optional "moves"
        } else if (tok == "fen") {
            std::vector<std::string> parts;
            while (is >> tok && tok != "moves") parts.push_back(tok);
            for (size_t i = 0; i < parts.size(); ++i) fen += (i ? " " : "") + parts[i];
        } else {
            return;                                 // malformed
        }
        std::vector<std::string> moves;
        if (tok == "moves") { std::string mv; while (is >> mv) moves.push_back(mv); }

        // --- T8.x: tree reuse. If the new line is the SAME start + an EXTENSION
        // of the moves we already applied, advance the existing tree (keeping the
        // already-searched subtree's visit stats) instead of rebuilding cold. ---
        bool reused = false;
        if (reuse_tree_ && tree_ && !current_startfen_.empty() && fen == current_startfen_ &&
            moves.size() >= current_moves_.size() &&
            std::equal(current_moves_.begin(), current_moves_.end(), moves.begin())) {
            bool ok = true;
            for (size_t k = current_moves_.size(); k < moves.size(); ++k) {
                const bool black = tree_->IsBlackToMove();
                const auto& board = tree_->GetPositionHistory().Last().GetBoard();
                lczero::Move m = UciToCanonicalMove(board, moves[k], black);
                if (m.is_null()) { ok = false; break; }
                tree_->MakeMove(m);                 // descends into child subtree (keeps visits)
            }
            // MakeMove already frees the head's siblings (ReleaseChildrenExceptOne).
            // Do NOT call TrimTreeAtHead() here: it discards the NEW head's own
            // subtree and visits, i.e. exactly what reusing the tree is for (it
            // did, until 2026-09-23, so ReuseTree never kept anything).
            reused = ok;
        }

        if (!reused) {                              // rebuild a fresh tree
            tree_ = std::make_unique<lczero::classic::NodeTree>();
            try {
                tree_->ResetToPosition(fen, {});    // bool = tree-reuse flag, not success
            } catch (const std::exception& e) {
                Send(std::string("info string bad FEN, using startpos: ") + e.what());
                tree_->ResetToPosition(kUciStartFen, {});
                current_startfen_.clear(); current_moves_.clear();
                return;
            }
            for (const std::string& mv : moves) {
                const bool black = tree_->IsBlackToMove();
                const auto& board = tree_->GetPositionHistory().Last().GetBoard();
                lczero::Move m = UciToCanonicalMove(board, mv, black);
                if (m.is_null()) break;             // illegal/unknown move: stop applying
                tree_->MakeMove(m);
            }
        }
        current_startfen_ = fen;
        current_moves_ = moves;
    }

    // go [nodes N | movetime ms | infinite | depth d | wtime/btime/winc/binc/movestogo |
    //     searchmoves m... | ponder]
    void HandleGo(std::istringstream& is) {
        StopSearch();
        if (!EnsureBackend()) { Send("bestmove 0000"); return; }
        int64_t nodes = 0, movetime = 0, wtime = 0, btime = 0, winc = 0, binc = 0, movestogo = 0;
        bool infinite = false, ponder = false;
        lczero::MoveList searchmoves;
        std::string tok;
        while (is >> tok) {
            if (tok == "nodes") is >> nodes;
            else if (tok == "movetime") is >> movetime;
            else if (tok == "wtime") is >> wtime;
            else if (tok == "btime") is >> btime;
            else if (tok == "winc") is >> winc;
            else if (tok == "binc") is >> binc;
            else if (tok == "movestogo") is >> movestogo;
            else if (tok == "infinite") infinite = true;
            else if (tok == "ponder") ponder = true;
            else if (tok == "depth" || tok == "mate") { std::string ign; is >> ign; }
            else if (tok == "searchmoves") {
                // the rest of the line is a list of moves (real coords)
                const bool black = tree_->IsBlackToMove();
                const auto& board = tree_->GetPositionHistory().Last().GetBoard();
                std::string mv;
                while (is >> mv) {
                    lczero::Move m = UciToCanonicalMove(board, mv, black);
                    if (!m.is_null()) searchmoves.push_back(m);
                }
            }
            // unknown go-params ignored
        }

        // --- time management: pick a budget for the side to move (U1.5) ---
        const bool root_black = tree_->IsBlackToMove();
        int64_t budget_ms = 0;
        if (movetime > 0) {
            budget_ms = movetime;
        } else if (wtime > 0 || btime > 0) {
            const int64_t mytime = root_black ? btime : wtime;
            const int64_t myinc  = root_black ? binc : winc;
            const int mtg = movestogo > 0 ? movestogo : 30;   // assume ~30 moves left
            budget_ms = mytime / mtg + static_cast<int64_t>(myinc * 0.8);
        }
        if (budget_ms > 0) budget_ms = std::max<int64_t>(1, budget_ms - move_overhead_ms_);

        std::unique_ptr<lczero::classic::SearchStopper> stopper;
        const bool no_stop = infinite || ponder;              // run until stop/ponderhit
        if (no_stop)            stopper = std::make_unique<InfiniteStopper>();
        else if (budget_ms > 0) stopper = std::make_unique<TimeStopper>(budget_ms);
        else                    stopper = std::make_unique<PlayoutCountStopper>(nodes > 0 ? nodes : default_visits_);

        // Apply MultiPV + any lc0 search-param passthrough (no backend rebuild).
        auto* od = parser_->GetMutableDefaultsOptions();
        od->Set<int>(lczero::classic::SearchParams::kMultiPvId, std::max(1, multipv_));
        for (const auto& kv : search_opts_) ApplySearchOpt(od, kv.first, kv.second);

        auto responder = std::make_unique<UciInfoResponder>(
            [this](const std::string& s) { Send(s); });      // periodic info
        search_start_ = std::chrono::steady_clock::now();
        search_ = std::make_unique<lczero::classic::Search>(
            *tree_, backend_.get(), std::move(responder), searchmoves,
            search_start_, std::move(stopper), no_stop,
            /*ponder=*/ponder, parser_->GetOptionsDict(), nullptr);
        searching_.store(true);
        const int threads = search_threads_;
        search_thread_ = std::thread([this, threads]() {
            search_->RunBlocking(threads);     // blocks until stopper fires OR Stop()
            EmitBestMove();
            searching_.store(false);
        });
    }

    // tree [nước ...]: các con của nút đạt được khi đi các nước đó (toạ độ thật) từ GỐC của cây tìm kiếm hiện có (thế
    // của `position` cuối cùng; cây còn nguyên sau `go` cho tới `position` khác / `ucinewgame`). Để xem lượt thăm phân bố
    // ra sao ở từng tầng mà không phải đổ cả cây (hàng nghìn nút) qua một lần.
    //   treenode N <lượt> Q <q> D <d> M <m> [T]      giá trị của nút, phía BÊN ĐI ở nút đó (T = thế kết thúc)
    //   treechild <nước> N <n> P <prior trong cây> Q <q> D <d> [T]   mỗi nước, nhiều lượt nhất trước (rồi P);
    //                                                Q / D phía bên đi ở nút (như RootStats); N 0 = chưa thăm (Q = Q nút)
    //   treeend                                      hoặc "treeerror <lý do>" (đang tìm, sai nước, nút chưa mở)
    void HandleTree(std::istringstream& is) {
        if (searching_.load()) { Send("treeerror dang tim kiem"); return; }
        if (!tree_) { Send("treeerror chua co the"); return; }
        lczero::classic::Node* node = tree_->GetCurrentHead();
        lczero::PositionHistory hist = tree_->GetPositionHistory();
        bool black = tree_->IsBlackToMove();
        std::string mv;
        while (is >> mv) {
            const lczero::Move m = UciToCanonicalMove(hist.Last().GetBoard(), mv, black);
            lczero::classic::Node* next = nullptr;
            if (!m.is_null() && node)
                for (const auto& e : node->Edges())
                    if (e.GetMove() == m) { next = e.node(); break; }
            if (!next || next->GetN() == 0) { Send("treeerror nut chua mo: " + mv); return; }
            hist.Append(m);
            black = !black;
            node = next;
        }
        if (!node) { Send("treeerror chua tim kiem"); return; }
        std::ostringstream os;
        os << std::fixed << std::setprecision(4) << "treenode N " << node->GetN() << " Q " << -node->GetWL() << " D "
           << node->GetD() << " M " << std::setprecision(1) << node->GetM() << (node->IsTerminal() ? " T" : "");
        Send(os.str());
        std::vector<lczero::classic::EdgeAndNode> edges;
        for (const auto& e : node->Edges()) edges.push_back(e);
        std::stable_sort(edges.begin(), edges.end(), [](const auto& a, const auto& b) {
            return a.GetN() != b.GetN() ? a.GetN() > b.GetN() : a.GetP() > b.GetP();
        });
        const float q0 = -node->GetWL(), d0 = node->GetD();
        for (const auto& e : edges) {
            std::ostringstream ln;
            ln << std::fixed << std::setprecision(4) << "treechild " << CanonicalMoveToUci(e.GetMove(), black) << " N "
               << e.GetN() << " P " << e.GetP() << " Q " << e.GetWL(q0) << " D " << e.GetD(d0)
               << (e.node() && e.node()->IsTerminal() ? " T" : "");
            Send(ln.str());
        }
        Send("treeend");
    }

    // Builds a principal-variation string (real coords) by following the
    // max-visit child chain from `first`. `black` = side-to-move at `first`.
    // Safe to call only when the tree is stable (workers joined). Returns the
    // number of plies via `out_len`.
    std::string ComputePvUci(lczero::classic::EdgeAndNode first, bool black,
                             int maxlen, int* out_len) {
        std::string pv;
        int len = 0;
        lczero::classic::EdgeAndNode e = first;
        while (!e.GetMove().is_null() && len < maxlen) {
            if (!pv.empty()) pv += " ";
            pv += CanonicalMoveToUci(e.GetMove(), black);
            ++len;
            lczero::classic::Node* child = e.node();
            if (!child || child->GetN() == 0) break;
            lczero::classic::EdgeAndNode bestc;
            uint64_t bn = 0;
            for (const auto& ce : child->Edges()) if (ce.GetN() >= bn) { bn = ce.GetN(); bestc = ce; }
            if (bestc.GetMove().is_null()) break;
            e = bestc;
            black = !black;
        }
        if (out_len) *out_len = len;
        return pv;
    }

    void EmitBestMove() {
        lczero::classic::Node* root = tree_ ? tree_->GetCurrentHead() : nullptr;
        if (!root) { Send("bestmove 0000"); return; }
        const bool root_black = tree_->IsBlackToMove();

        // Root edges sorted by visits (best first).
        std::vector<lczero::classic::EdgeAndNode> edges;
        for (const auto& e : root->Edges()) edges.push_back(e);
        std::sort(edges.begin(), edges.end(),
                  [](const lczero::classic::EdgeAndNode& a, const lczero::classic::EdgeAndNode& b) {
                      return a.GetN() > b.GetN();
                  });
        if (edges.empty() || edges[0].GetMove().is_null()) { Send("bestmove 0000"); return; }

        const int64_t nodes = static_cast<int64_t>(root->GetN());
        const int64_t ms = std::max<int64_t>(1,
            std::chrono::duration_cast<std::chrono::milliseconds>(
                std::chrono::steady_clock::now() - search_start_).count());
        const int64_t nps = nodes * 1000 / ms;
        const int K = std::min<int>(std::max(1, multipv_), static_cast<int>(edges.size()));

        // Final `info` lines (one per MultiPV; multipv 1 = best move). These carry
        // the PV (computed safely now that workers have joined).
        for (int i = K - 1; i >= 0; --i) {
            // Score of PLAYING edges[i], from the ROOT's perspective. Mirror lc0's
            // canonical reporting (classic/search.cc SendUciInfo): the value is
            // `edge.GetWL(default_wl)` used DIRECTLY (NO extra negation), with
            // default_wl = -root.WL as the FPU for an unvisited edge. GetWL() is
            // already root-relative here — for terminal children, MakeTerminal
            // stores wl_ white-absolute (WHITE_WON=+1), which at the (white-POV)
            // edge is the correct sign. The previous `-` double-negated, flipping
            // the sign of terminal/mate scores (a won mate showed as -12000). This
            // is DISPLAY ONLY; move choice is by visit count, unaffected.
            const float q = edges[i].GetWL(static_cast<float>(-root->GetWL()));
            const float d = edges[i].GetD(root->GetD());
            int w, dr, l; WdlPermille(q, d, w, dr, l);
            int pvlen = 0;
            const std::string pv = ComputePvUci(edges[i], root_black, 24, &pvlen);
            std::ostringstream os;
            os << "info depth " << pvlen << " multipv " << (i + 1)
               << " score cp " << QToCp(q) << " wdl " << w << " " << dr << " " << l
               << " nodes " << nodes << " nps " << nps << " time " << ms
               << " pv " << pv;
            Send(os.str());
        }

        // DepthStats: where the playouts of this search ended, read off the finished tree.
        // A node at depth d (edges from the root) with N visits and children with visits N_c
        // was the END of N - sum(N_c) playouts (one for each leaf evaluated there, more for a
        // terminal node that was visited again). So:
        //   leaf[d] = playouts that ended at depth d      (sums to the number of playouts)
        //   mean    = sum(d * leaf[d]) / sum(leaf)        (float; the periodic `info depth` is this, truncated)
        //   max     = deepest node that holds a playout   (`seldepth`)
        //   term    = playouts that ended on a terminal node (mate / draw rule), tmin = its shallowest depth
        //   nodes   = nodes of the tree with at least one visit
        //   pvfull  = length of the most-visited chain from the root (the `pv` above stops at 24 plies)
        //   pvn10/pvn50 = how long that chain stays on nodes with >= 10 / >= 50 visits
        // Fields of one line: depthstats nodes <n> playouts <p> mean <m> max <M> term <t> tmin <d|-1> pvfull <L> pvn10 <a> pvn50 <b> leaf <l0,l1,...>
        if (depth_stats_) {
            std::vector<int64_t> leaf;
            int64_t node_count = 0, term = 0, plays = 0;
            int tmin = -1;
            double dsum = 0.0;
            std::vector<std::pair<lczero::classic::Node*, int>> stack;
            stack.emplace_back(root, 0);
            while (!stack.empty()) {
                auto [nd, d] = stack.back();
                stack.pop_back();
                ++node_count;
                int64_t child_sum = 0;
                for (const auto& ce : nd->Edges()) {
                    lczero::classic::Node* c = ce.node();
                    if (c && c->GetN() > 0) { child_sum += c->GetN(); stack.emplace_back(c, d + 1); }
                }
                const int64_t ends = static_cast<int64_t>(nd->GetN()) - child_sum;
                if (ends > 0) {
                    if (static_cast<int>(leaf.size()) <= d) leaf.resize(d + 1, 0);
                    leaf[d] += ends;
                    plays += ends;
                    dsum += static_cast<double>(d) * static_cast<double>(ends);
                    if (nd->IsTerminal()) { term += ends; if (tmin < 0 || d < tmin) tmin = d; }
                }
            }
            int pvfull = 0, pvn10 = 0, pvn50 = 0;
            {
                lczero::classic::EdgeAndNode e = edges[0];
                while (!e.GetMove().is_null() && pvfull < 400) {
                    ++pvfull;
                    if (e.GetN() >= 10) pvn10 = pvfull;
                    if (e.GetN() >= 50) pvn50 = pvfull;
                    lczero::classic::Node* child = e.node();
                    if (!child || child->GetN() == 0) break;
                    lczero::classic::EdgeAndNode bestc;
                    uint64_t bn = 0;
                    for (const auto& ce : child->Edges()) if (ce.GetN() >= bn) { bn = ce.GetN(); bestc = ce; }
                    if (bestc.GetMove().is_null()) break;
                    e = bestc;
                }
            }
            std::ostringstream os;
            os << "info string depthstats nodes " << node_count << " playouts " << plays
               << " mean " << std::fixed << std::setprecision(4) << (plays ? dsum / static_cast<double>(plays) : 0.0)
               << " max " << (static_cast<int>(leaf.size()) - 1) << " term " << term << " tmin " << tmin
               << " pvfull " << pvfull << " pvn10 " << pvn10 << " pvn50 " << pvn50 << " leaf ";
            for (size_t i = 0; i < leaf.size(); ++i) os << (i ? "," : "") << leaf[i];
            Send(os.str());
        }

        // RootStats: for the same K moves, how the search spent its visits. N = visits,
        // P = prior as stored in the tree (after policy softmax temperature and, when
        // noise is on, after Dirichlet noise), Q = value of playing the move from the
        // root's side (what `score cp` reports). A move with high Q but few N was
        // under-explored: PUCT only visits a child in proportion to Q + U(P, N).
        // Pnet = the network's own prior for the move (after PolicySoftmaxTemp, BEFORE
        // Dirichlet noise): from the backend cache, or one more NN run of the root when
        // the entry is gone (only with RootStats on). Absent if neither is available.
        if (root_stats_) {
            std::vector<float> pnet;
            if (backend_) {
                const auto& hist = tree_->GetPositionHistory();
                const lczero::MoveList legal = hist.Last().GetBoard().GenerateLegalMoves();
                const lczero::EvalPosition ep{
                    &hist, std::span<const lczero::Move>(legal.begin(), legal.size())};
                std::optional<lczero::EvalResult> r = backend_->GetCachedEvaluation(ep);
                if (!r && !legal.empty()) {
                    lczero::EvalResult fresh{};
                    fresh.p.resize(legal.size());
                    auto comp = backend_->CreateComputation();
                    comp->AddInput(ep, fresh.AsPtr());
                    comp->ComputeBlocking();
                    r = fresh;
                }
                if (r && !r->p.empty()) {
                    pnet.assign(lczero::kPolicySize, -1.0f);
                    for (size_t j = 0; j < legal.size() && j < r->p.size(); ++j) {
                        const uint16_t idx = lczero::MoveToNNIndex(legal[j], 0);
                        if (idx < lczero::kPolicySize) pnet[idx] = r->p[j];
                    }
                }
            }
            for (int i = 0; i < K; ++i) {
                std::ostringstream os;
                os << "info string stat " << CanonicalMoveToUci(edges[i].GetMove(), root_black)
                   << " N " << edges[i].GetN() << " P " << std::fixed << std::setprecision(4) << edges[i].GetP()
                   << " Q " << std::setprecision(3) << edges[i].GetWL(static_cast<float>(-root->GetWL()));
                if (!pnet.empty()) {
                    const uint16_t idx = lczero::MoveToNNIndex(edges[i].GetMove(), 0);
                    if (idx < lczero::kPolicySize && pnet[idx] >= 0.0f)
                        os << " Pnet " << std::setprecision(4) << pnet[idx];
                }
                Send(os.str());
            }
        }

        // Move selection: greedy (best) by default; with Temperature>0 (and within TempCutoffPly) drawn exactly as
        // self-play and the arena draw it (SelectMoveEdge: weight (N / N_max)^(1 / T), without the moves more than
        // TempEloCutoff Elo below the most visited).
        lczero::classic::EdgeAndNode chosen = edges[0];
        // Plies already played since the `position` start (0 for its first move).
        // Not the history length: that was one short, and NodeTree trims the
        // history back to 100 plies once it reaches 200.
        const int ply = static_cast<int>(current_moves_.size());
        if (temperature_ > 0 && (temp_cutoff_ply_ == 0 || ply < temp_cutoff_ply_)) {
            chosen = lczero::SelectMoveEdge(root, temperature_ / 1000.0f, temp_elo_cutoff_);
        }

        // bestmove (+ ponder = the predicted reply = 2nd move of the chosen line).
        std::string out = "bestmove " + CanonicalMoveToUci(chosen.GetMove(), root_black);
        lczero::classic::Node* child = chosen.node();
        if (child && child->GetN() > 0) {
            lczero::classic::EdgeAndNode pe; uint64_t pn = 0;
            for (const auto& ce : child->Edges()) if (ce.GetN() >= pn) { pn = ce.GetN(); pe = ce; }
            if (!pe.GetMove().is_null())
                out += " ponder " + CanonicalMoveToUci(pe.GetMove(), !root_black);
        }
        Send(out);
    }

    bool EnsureBackend() {
        if (!backend_dirty_ && backend_) return true;
        parser_ = std::make_unique<lczero::OptionsParser>();
        lczero::classic::SearchParams::Populate(parser_.get());
        auto* d = parser_->GetMutableDefaultsOptions();
        d->Set<float>(lczero::SharedBackendParams::kPolicySoftmaxTemp, policy_temp_);
        d->Set<std::string>(lczero::SharedBackendParams::kHistoryFill, "always");  // ghi lai cho dung; mang luon ma hoa ALWAYS (onnx_backend.cc)
        d->Set<float>(lczero::classic::BaseSearchParams::kNoiseEpsilonId, 0.0f);  // play hard: no noise
        d->Set<std::string>(lczero::SharedBackendParams::kWeightsId, weights_);
        std::string bopts;
        if (provider_ == "cuda")
            bopts = "provider=cuda,fixed_batch=" + std::to_string(std::max(1, fixed_batch_));
        else if (provider_ == "fzcuda")   // the self-play network runner (.fzw weights), same keys as --selfplay
            bopts = "provider=fzcuda,fixed_batch=" + std::to_string(std::max(1, fixed_batch_));
        else if (provider_ == "dml")   // DirectML: dynamic batch; threads= covers any CPU-fallback ops
            bopts = "provider=dml,threads=" + std::to_string(std::max(1, backend_threads_));
        else if (provider_ == "dual")   // Android: GPU (GpuWeightsFile, .tflite) + CPU (WeightsFile, .onnx) together; Threads 2
            bopts = "provider=dual,threads=" + std::to_string(std::max(1, backend_threads_)) + ",gpu_weights=" + gpu_weights_;
        else if (provider_ == "gpu")   // Android GPU (TFLite GPU delegate): fixed batch from the .tflite, threads= for CPU ops
            bopts = "provider=gpu,threads=" + std::to_string(std::max(1, backend_threads_));
        else if (provider_ == "xnnpack")   // XNNPACK CPU kernels: dynamic batch, its own pool of threads=
            bopts = "provider=xnnpack,threads=" + std::to_string(std::max(1, backend_threads_));
        else if (provider_ == "nnapi" || provider_ == "nnapi-fp16")   // Android accelerator: fixed batch, CPU EP for the rest
            bopts = "provider=nnapi,threads=" + std::to_string(std::max(1, backend_threads_)) + ",fixed_batch=" +
                    std::to_string(std::max(1, fixed_batch_)) + (provider_ == "nnapi-fp16" ? ",nnapi.fp16=1" : "");
        else
            bopts = "threads=" + std::to_string(std::max(1, backend_threads_));
        d->Set<std::string>(lczero::SharedBackendParams::kBackendOptionsId, bopts);
        // Passthrough options the backend reads at construction (nn-cache-size,
        // nn-cache-compact, policy-softmax-temp) must be in place before it is built.
        for (const auto& kv : search_opts_) ApplySearchOpt(d, kv.first, kv.second);
        if (injected_backend_) {   // tests: keep the injected backend
            backend_dirty_ = false;
            return true;
        }
        try {
            backend_ = arena_make_backend(parser_->GetOptionsDict());
            backend_dirty_ = false;
            return true;
        } catch (const std::exception& e) {
            backend_.reset();
            Send(std::string("info string failed to load backend: ") + e.what());
            return false;
        }
    }

    void StopSearch() {        // graceful: stop + reap (also emits bestmove)
        if (search_ && searching_.load()) search_->Stop();
        if (search_thread_.joinable()) search_thread_.join();
        search_.reset();
        searching_.store(false);
    }
    void AbortSearch() {       // quit: no bestmove
        if (search_ && searching_.load()) search_->Abort();
        if (search_thread_.joinable()) search_thread_.join();
        search_.reset();
        searching_.store(false);
    }
    void ReapIfDone() {        // join a search that self-terminated (nodes/movetime)
        if (search_thread_.joinable() && !searching_.load()) {
            search_thread_.join();
            search_.reset();
        }
    }

    std::string weights_, provider_;
    int fixed_batch_;
    int backend_threads_ = 1, search_threads_ = 1;
    std::string gpu_weights_;
    int default_visits_ = 800, move_overhead_ms_ = 30, multipv_ = 1;
    int temperature_ = 0, temp_cutoff_ply_ = 0;   // difficulty: move-selection temperature (permille)
    float temp_elo_cutoff_ = 0.0f;                // with the temperature: strike out moves this many Elo below the best (0 = off)
    bool reuse_tree_ = true;                       // keep MCTS tree across moves (T8.x)
    bool root_stats_ = false;                      // RootStats: per-root-move N / P / Q after each search (debug)
    bool depth_stats_ = false;                     // DepthStats: how deep the playouts of the last search went
    float policy_temp_ = 1.359f;                    // lc0 default (PolicySoftmaxTemp)
    bool backend_dirty_ = true;
    bool injected_backend_ = false;                // see InjectBackend (tests only)
    std::chrono::steady_clock::time_point search_start_;
    std::string current_startfen_;                 // for tree-reuse prefix matching
    std::vector<std::string> current_moves_;
    std::map<std::string, std::string> search_opts_;  // lc0 search-param passthrough (T8.3)

    std::unique_ptr<lczero::OptionsParser> parser_;
    std::unique_ptr<lczero::Backend> backend_;
    std::unique_ptr<lczero::classic::NodeTree> tree_;
    std::unique_ptr<lczero::classic::Search> search_;
    std::thread search_thread_;
    std::atomic<bool> searching_{false};
    std::mutex io_mu_;
    bool queue_mode_ = false;                 // FFI: Send() -> out_q_ instead of stdout
    std::deque<std::string> out_q_;           // output lines for fz_poll (guarded by io_mu_)
};

void run_uci_nn(const std::string& weights, const std::string& provider, int fixed_batch) {
    setup_custom_variant();
    UciNnEngine engine(weights, provider, fixed_batch);
    engine.Loop();
}

// ===========================================================================
// C ABI (Android FFI). Wraps the UCI engine so Dart (dart:ffi) drives it via a
// native libfairyzero.so instead of spawning a process (Android forbids that).
// The Dart side speaks the SAME UCI protocol as the desktop UciProcessEngine;
// only the transport changes (fz_send/fz_poll vs stdin/stdout pipes). Output
// (info/bestmove/legalmoves/result/fen) is produced asynchronously by the search
// worker thread and buffered; the Dart side polls fz_poll to drain it.
// ===========================================================================
extern "C" {

void* fz_create(const char* model_path, const char* provider) {
    try {
        static std::once_flag init_once;
        std::call_once(init_once, [] {
            init_engine_globals();     // full Fairy-Stockfish init (no main() on Android)
            setup_custom_variant();
        });
        auto* e = new UciNnEngine(model_path ? model_path : "",
                                  (provider && *provider) ? provider : "cpu", 16);
        e->EnableQueueMode();
        return e;
    } catch (...) {
        return nullptr;
    }
}

}  // extern "C"

// Tests only (declared in app/uci_nn_engine.h, not in the C ABI): an engine
// driven exactly like fz_create's, but searching with `backend`, so the UCI
// logic can be tested fast and deterministically without a network file.
void* fz_create_with_backend(std::unique_ptr<lczero::Backend> backend) {
    void* h = fz_create("", "cpu");
    if (h) static_cast<UciNnEngine*>(h)->InjectBackend(std::move(backend));
    return h;
}

extern "C" {

void fz_send(void* handle, const char* uci_line) {
    if (handle && uci_line) static_cast<UciNnEngine*>(handle)->HandleLine(uci_line);
}

// Pops ONE output line into `out` (NUL-terminated, truncated to out_cap-1).
// Returns the length written, or 0 if the queue is currently empty.
int fz_poll(void* handle, char* out, int out_cap) {
    if (!handle || !out || out_cap <= 0) return 0;
    std::string line;
    if (!static_cast<UciNnEngine*>(handle)->PopOutput(line)) return 0;
    int n = static_cast<int>(std::min<std::size_t>(line.size(),
                                                   static_cast<std::size_t>(out_cap - 1)));
    std::memcpy(out, line.data(), n);
    out[n] = '\0';
    return n;
}

void fz_destroy(void* handle) {
    delete static_cast<UciNnEngine*>(handle);
}

}  // extern "C"

// --play: a minimal ASCII terminal game vs the MCTS+NN engine (T8.x). For quick
// human testing without a GUI; the real interface is --uci-nn.
