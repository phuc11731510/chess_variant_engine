project('custom_engine', 'cpp',
  version: '1.0.0',
  default_options: [
    'cpp_std=gnu++20',
    'optimization=3',
    'warning_level=1',
  ]
)

cc = meson.get_compiler('cpp')
fs = import('fs')

# CPU Architecture specific flags. AVX2/FMA only exist on x86; on ARM (aarch64/
# Android) we pass nothing here and rely on scalar/NEON fallbacks (Stockfish core
# via its USE_* macros, onnx_backend via FZ_X86_SIMD).
#
# 2026-11-20 (speed first): on x86-64 the default is the x86-64-v3 level (AVX2, FMA, BMI1/2, LZCNT, MOVBE: every CPU of
# the last ten years, including every Colab host) plus -DUSE_POPCNT. Without USE_POPCNT the 128-bit bitboard popcount
# is eight table lookups instead of two popcnt instructions; measured with `custom_engine --bench-cpu` (GCC 13, Docker):
# move generation of a 77-move position 11.5-11.9 -> 10.1-10.6 us, history append+pop 345 -> 306 ns (about 10%).
# LTO was tried and was SLOWER (12.9-13.7 us), so it stays off. -Dportable=true = the old flags (AVX2 + FMA only).
if cc.get_id() == 'msvc'
  add_project_arguments('/arch:AVX2', language: 'cpp')
  if not get_option('portable')
    add_project_arguments('-DUSE_POPCNT', language: 'cpp')
  endif
elif host_machine.cpu_family() == 'x86_64'
  if get_option('portable')
    add_project_arguments('-mavx2', '-mfma', language: 'cpp')
  else
    add_project_arguments('-march=x86-64-v3', '-DUSE_POPCNT', language: 'cpp')
  endif
elif host_machine.cpu_family() == 'x86'
  add_project_arguments('-mavx2', '-mfma', language: 'cpp')
endif

# Clang (e.g. the Android NDK) has a low default constexpr step budget (~1M); the
# big compile-time flip LUTs (~11*16384 iters) exceed it. GCC's default is higher,
# so the desktop build is unaffected. Raise it for clang only.
if cc.get_id() == 'clang'
  add_project_arguments('-fconstexpr-steps=100000000', language: 'cpp')
endif


# Preprocessor definitions
add_project_arguments('-DLARGEBOARDS', language: 'cpp')
add_project_arguments('-DALLVARS', language: 'cpp')
add_project_arguments('-DPRECOMPUTED_MAGICS', language: 'cpp')
add_project_arguments('-DNNUE_EMBEDDING_OFF', language: 'cpp')
add_project_arguments('-DNDEBUG', language: 'cpp')
add_project_arguments('-DLCZERO_MCTS', language: 'cpp')

# OS-specific flags
if host_machine.system() == 'windows'
  add_project_arguments('-DNOMINMAX', language: 'cpp')
else
  add_project_arguments('-DUSE_PTHREADS', language: 'cpp')
endif

# CUDA Execution Provider (Linux/Colab GPU). Requires a GPU ONNX Runtime package.
if get_option('playout_stats')
  add_project_arguments('-DFZ_PLAYOUT_STATS', language: 'cpp')
  message('Playout statistics ENABLED (-DFZ_PLAYOUT_STATS)')
endif

if get_option('use_cuda')
  add_project_arguments('-DUSE_CUDA', language: 'cpp')
  message('CUDA Execution Provider ENABLED (-DUSE_CUDA)')
endif

# ONNX Runtime loaded at run time (Linux, Colab): the macro makes the ONNX Runtime C++ API wait for Ort::InitApi() instead of
# calling OrtGetApiBase() while the program starts; neural/ort_loader.cc dlopens the library and calls it. Declared before any target.
ort_dlopen = get_option('onnxruntime_dlopen') and host_machine.system() == 'linux'
if ort_dlopen
  add_project_arguments('-DORT_API_MANUAL_INIT', language: 'cpp')
  message('ONNX Runtime will be loaded at run time (-DORT_API_MANUAL_INIT)')
endif

# CUDA network runner (-Duse_fzcuda=true): the language and the macro are declared here, before any target (meson refuses project
# arguments after one); the library itself is declared just before the executable.
if get_option('use_fzcuda')
  if host_machine.system() != 'linux'
    error('use_fzcuda needs Linux (the CUDA runner is the Colab / T4 path)')
  endif
  add_languages('cuda', native: false)
  add_project_arguments('-DUSE_FZCUDA', language: 'cpp')
  message('CUDA network runner ENABLED (-DUSE_FZCUDA)')
endif

# ONNX Runtime root: platform-specific. Windows uses the bundled CPU package;
# non-Windows (Linux/Colab) uses the GPU package pointed to by -Donnxruntime_dir=.
if host_machine.system() == 'windows'
  if get_option('use_dml')
    onnx_root = get_option('onnxruntime_dir_win_dml')
    add_project_arguments('-DUSE_DML', language: 'cpp')
    message('DirectML Execution Provider ENABLED (-DUSE_DML), package: ' + onnx_root)
  else
    onnx_root = 'third_party/onnxruntime-win-x64-1.18.0'
  endif
else
  onnx_root = get_option('onnxruntime_dir')
endif

# Include directories
inc_dirs = include_directories(
  onnx_root / 'include',
  'src/lczero_chess',
  'src',
  'src/chess',
  'src/chess/nnue',
  'src/chess/syzygy'
)

# Threading dependency
thread_dep = dependency('threads')

# Chess variant source files (Fairy-Stockfish)
chess_sources = files(
  'src/chess/benchmark.cpp',
  'src/chess/bitbase.cpp',
  'src/chess/bitboard.cpp',
  'src/chess/endgame.cpp',
  'src/chess/evaluate.cpp',
  'src/chess/material.cpp',
  'src/chess/misc.cpp',
  'src/chess/movegen.cpp',
  'src/chess/movepick.cpp',
  'src/chess/pawns.cpp',
  'src/chess/position.cpp',
  'src/chess/psqt.cpp',
  'src/chess/search.cpp',
  'src/chess/thread.cpp',
  'src/chess/timeman.cpp',
  'src/chess/tt.cpp',
  'src/chess/uci.cpp',
  'src/chess/ucioption.cpp',
  'src/chess/tune.cpp',
  'src/chess/partner.cpp',
  'src/chess/parser.cpp',
  'src/chess/piece.cpp',
  'src/chess/variant.cpp',
  'src/chess/xboard.cpp',
  'src/chess/syzygy/tbprobe.cpp',
  'src/chess/nnue/evaluate_nnue.cpp',
  'src/chess/nnue/features/half_ka_v2.cpp',
  'src/chess/nnue/features/half_ka_v2_variants.cpp',
  'src/lczero_chess/chess/board.cc',
  'src/lczero_chess/chess/position.cc',
  'src/lczero_chess/chess/encoder.cc',
  'src/lczero_chess/utils/string.cc'
)

# Classic search source files (Lc0-master)
search_sources = files(
  'src/search/classic/node.cc',
  'src/search/classic/search.cc',
  'src/search/classic/params.cc',
  'src/search/classic/stoppers/timemgr.cc'
)

# Phase 4 neural backend source files
neural_sources = files(
  'src/lczero_chess/neural/network_output.cc',
  'src/lczero_chess/neural/ort_loader.cc',
  'src/lczero_chess/neural/onnx_backend.cc',
  'src/lczero_chess/neural/zero_heap_cache.cc',
  'src/lczero_chess/neural/batching_backend.cc',
  'src/lczero_chess/neural/dual_backend.cc'
)
# Android: GPU backend (TFLite + GPU delegate, libraries dlopened at run time; the app ships them).
if host_machine.system() == 'android'
  neural_sources += files('src/lczero_chess/neural/tflite_backend.cc')
  add_project_arguments('-DUSE_TFLITE', language: 'cpp')
endif

# Training data (self-play) source files
trainingdata_sources = files(
  'src/lczero_chess/trainingdata/writer.cc',
  'src/lczero_chess/trainingdata/game_v6.cc',
  'src/lczero_chess/selfplay/training_extract.cc',
  'src/lczero_chess/selfplay/selfplay_game.cc',
  'src/lczero_chess/selfplay/selfplay_driver.cc'
)

# Engine sources (shared by the executable and the FFI shared library; main.cc is
# added only to the executable — the .so uses the C ABI in uci_nn_engine.cc instead).
engine_sources = files(
  'src/app/variant_setup.cc',
  'src/app/backend_factory.cc',
  'src/app/uci_coords.cc',
  'src/app/search_opts.cc',
  'src/app/arena_mode.cc',
  'src/app/uci_nn_engine.cc',
  'src/app/play_mode.cc',
  'src/app/cli.cc',
  'src/app/selfplay_mode.cc',
  'src/app/bench_nn.cc',
  'src/app/bench_cpu.cc',
  # Built-in self-tests, one file per area (see src/tests/README.md).
  'src/tests/test_ep.cc',
  'src/tests/test_board.cc',
  'src/tests/test_rules.cc',
  'src/tests/test_nn_io.cc',
  'src/tests/test_trainingdata.cc',
  'src/tests/test_search.cc',
  'src/tests/test_search_logic.cc',
  'src/tests/test_history.cc',
  'src/tests/test_rules_oracle.cc',
  'src/tests/test_neural.cc',
  'src/tests/test_fzcuda.cc',
  'src/tests/test_app.cc'
)

# ONNX Runtime link dependency (platform-specific root resolved above).
onnx_lib_dir = meson.current_source_dir() / onnx_root / 'lib'
if ort_dlopen
  onnx_dep = declare_dependency(link_args: ['-ldl'])   # the library is opened by neural/ort_loader.cc, not linked
else
  onnx_dep = cc.find_library('onnxruntime', dirs: onnx_lib_dir, required: true)
endif

if host_machine.system() == 'windows'
  # Bundle the DLL next to the .exe (Windows loader needs it alongside).
  configure_file(
    input: onnx_root / 'lib/onnxruntime.dll',
    output: 'onnxruntime.dll',
    copy: true
  )
  # DirectML build ships an extra DirectML.dll the loader also needs.
  if get_option('use_dml')
    configure_file(
      input: onnx_root / 'lib/DirectML.dll',
      output: 'DirectML.dll',
      copy: true
    )
  endif
endif
# On Linux the loader finds libonnxruntime.so via the executable rpath below
# (build_rpath) or LD_LIBRARY_PATH; no copy needed.

# zlib for gzip training data (optional: falls back to raw .bin if absent)
zlib_dep = dependency('zlib', required: false)
if not zlib_dep.found()
  zlib_dep = cc.find_library('z', required: false)
endif
if zlib_dep.found()
  add_project_arguments('-DHAVE_ZLIB', language: 'cpp')
endif
# liblzma for the compact v6 game files (.xz, ~4.8x smaller than .gz; see
# python/trainingdata_v6.py). Optional: without it self-play writes .gz (or .bin).
# Linux/Colab: apt-get install liblzma-dev (runtime liblzma.so.5 is always there).
lzma_dep = dependency('liblzma', required: false)
if not lzma_dep.found()
  lzma_dep = cc.find_library('lzma', required: false)
endif
if lzma_dep.found()
  add_project_arguments('-DHAVE_LZMA', language: 'cpp')
  message('liblzma found: training data will be v6 game files (.xz)')
elif zlib_dep.found()
  message('liblzma NOT found: training data will be gzip-compressed records (.gz)')
else
  message('liblzma and zlib NOT found: training data will be uncompressed (.bin)')
endif

# CUDA network runner: the .cu kernels and the plain C++ around them go into one static library that the executable (and the FFI
# library) link. The CUDA runtime is linked statically (nvcc's default); cuBLASLt is loaded with dlopen by the runner itself,
# so the binary has no run-time link dependency on any CUDA library.
fz_dep = []
if get_option('use_fzcuda')
  fz_lib = static_library('fzcuda',
    files(
      'src/lczero_chess/neural/fz/fz_kernels.cu',
      'src/lczero_chess/neural/fz/fz_net.cu',
      'src/lczero_chess/neural/fz/fz_selftest.cu',
      'src/lczero_chess/neural/fz/fzw_file.cc',
      'src/lczero_chess/neural/fz/fzcuda_backend.cc'
    ),
    include_directories: inc_dirs,
    # Turing (T4, sm_75): SASS for it, and PTX so a newer GPU still runs it.
    cuda_args: ['-gencode=arch=compute_75,code=sm_75', '-gencode=arch=compute_75,code=compute_75', '-lineinfo'],
    override_options: ['cuda_std=c++17'],
    pic: true)
  fz_dep = declare_dependency(
    link_with: fz_lib,
    link_args: ['-L' + get_option('fzcuda_toolkit') / 'lib64', '-lcudart_static', '-ldl', '-lrt'])
endif

# Allocator options linking
deps = [thread_dep, onnx_dep, fz_dep]
if zlib_dep.found()
  deps += zlib_dep
endif
if lzma_dep.found()
  deps += lzma_dep
endif
malloc_opt = get_option('malloc')
if malloc_opt == 'mimalloc' and cc.get_id() == 'msvc'
  if get_option('b_vscrt') != 'md' and get_option('b_vscrt') != 'mdd'
    error('You need -Db_vscrt=md (or mdd) to use mimalloc')
  endif
  add_project_link_arguments('/INCLUDE:mi_version', language : 'cpp')
  deps += cc.find_library('mimalloc-override', dirs: get_option('mimalloc_libdir'), required: true)
elif malloc_opt != ''
  deps += cc.find_library(malloc_opt, required: true)
endif

# Build the executable. On Linux, embed the ONNX Runtime lib dir as an rpath so
# the binary loads libonnxruntime.so without needing LD_LIBRARY_PATH.
exe_kwargs = {}
if host_machine.system() != 'windows'
  exe_kwargs += {'build_rpath': onnx_lib_dir}
endif
executable('custom_engine',
  sources: [chess_sources, search_sources, neural_sources, trainingdata_sources, engine_sources, files('src/main.cc')],
  include_directories: inc_dirs,
  dependencies: deps,
  install: true,
  kwargs: exe_kwargs
)

# FFI shared library (libfairyzero.so / fairyzero.dll): the engine + C ABI
# (fz_create/send/poll/destroy in uci_nn_engine.cc), no main(). Android loads this
# via dart:ffi. ANDROID-ONLY — gated on the FFI test harness being present: the
# portable/Colab bundle (package.ps1) does NOT copy tools/, so a training/Colab
# build skips these and only builds custom_engine (which is all it needs). The full
# repo + the Android cross-build have tools/fz_test.cc, so they still build the .so.
if fs.exists('tools' / 'fz_test.cc')
  fairyzero_lib = shared_library('fairyzero',
    sources: [chess_sources, search_sources, neural_sources, trainingdata_sources, engine_sources],
    include_directories: inc_dirs,
    dependencies: deps,
    install: true,
    kwargs: exe_kwargs
  )

  # Small harness that drives the C ABI through the .so (proves the FFI seam works).
  executable('fz_test',
    sources: files('tools/fz_test.cc'),
    link_with: fairyzero_lib,
    include_directories: inc_dirs,
    dependencies: deps,
    kwargs: exe_kwargs
  )
endif
