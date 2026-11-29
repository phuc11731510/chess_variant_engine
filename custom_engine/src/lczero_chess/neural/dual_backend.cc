#include "neural/dual_backend.h"

#include <algorithm>

namespace lczero {

class DualComputation : public BackendComputation {
 public:
  DualComputation(DualBackend* owner, int device)
      : owner_(owner), device_(device), inner_(owner->be_[device]->CreateComputation()) {}

  ~DualComputation() override { owner_->busy_[device_].fetch_sub(1, std::memory_order_acq_rel); }

  size_t UsedBatchSize() const override { return inner_->UsedBatchSize(); }

  AddInputResult AddInput(const EvalPosition& pos, EvalResultPtr result) override {
    return inner_->AddInput(pos, result);
  }

  void ComputeBlocking() override {
    const size_t n = inner_->UsedBatchSize();
    inner_->ComputeBlocking();
    owner_->evaluated_[device_].fetch_add(n, std::memory_order_relaxed);
  }

 private:
  DualBackend* owner_;
  const int device_;
  std::unique_ptr<BackendComputation> inner_;
};

DualBackend::DualBackend(std::unique_ptr<Backend> first, std::unique_ptr<Backend> second)
    : be_{std::move(first), std::move(second)} {}

BackendAttributes DualBackend::GetAttributes() const {
  const BackendAttributes a = be_[0]->GetAttributes(), b = be_[1]->GetAttributes();
  return BackendAttributes{.has_mlh = a.has_mlh && b.has_mlh,
                           .has_wdl = a.has_wdl && b.has_wdl,
                           .runs_on_cpu = false,
                           .suggested_num_search_threads = 2,
                           .recommended_batch_size = a.recommended_batch_size,
                           .maximum_batch_size = std::min(a.maximum_batch_size, b.maximum_batch_size)};
}

std::unique_ptr<BackendComputation> DualBackend::CreateComputation() {
  // Reserve the less busy device (a computation holds it from creation, while its thread gathers, to the end).
  std::lock_guard<std::mutex> lk(pick_);   // two threads choosing at once must not both take the idle device
  const int d = busy_[1].load(std::memory_order_acquire) < busy_[0].load(std::memory_order_acquire) ? 1 : 0;
  busy_[d].fetch_add(1, std::memory_order_acq_rel);
  return std::make_unique<DualComputation>(this, d);
}

}  // namespace lczero
