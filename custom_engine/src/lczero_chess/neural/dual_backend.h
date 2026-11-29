#pragma once

// Two network backends behind one: each computation goes to the device with the fewest computations in flight (ties: the
// first one). With two search threads (UCI Threads 2) each thread's minibatch therefore runs on its own device, so a phone
// evaluates on the GPU and on the CPU at the same time: Galaxy A36 (2026-11-29), alone GPU 87 / CPU 84 positions per second,
// together 90 + 76.

#include <array>
#include <atomic>
#include <memory>
#include <mutex>

#include "neural/backend.h"

namespace lczero {

class DualBackend : public Backend {
 public:
  DualBackend(std::unique_ptr<Backend> first, std::unique_ptr<Backend> second);

  BackendAttributes GetAttributes() const override;
  std::unique_ptr<BackendComputation> CreateComputation() override;

  // Positions each device has evaluated since the backend was built (for `info string`).
  size_t Evaluated(int device) const { return evaluated_[device].load(std::memory_order_relaxed); }

 private:
  friend class DualComputation;
  std::array<std::unique_ptr<Backend>, 2> be_;
  std::mutex pick_;
  std::array<std::atomic<int>, 2> busy_{};
  std::array<std::atomic<size_t>, 2> evaluated_{};
};

}  // namespace lczero
