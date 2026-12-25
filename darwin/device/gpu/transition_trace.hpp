// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <array>
#include <atomic>
#include <cstdint>
#include <mutex>
#include <span>

namespace uml::gpu {

/* A short diagnostic window. Never retain images, thread names or addresses.
 * Callbacks may arrive after a new measurement has begun. */
class TransitionTrace final {
public:
    using Word = std::uint64_t;
    using Event = std::array<Word, 6>;

    void setMinimumDuration(bool requested, unsigned rate)
    {
        spaced_.store(requested && rate == 60);
    }

    bool spaced(bool fallback) const
    {
        return !fallback && spaced_.load(std::memory_order_relaxed);
    }

    Word begin()
    {
        std::lock_guard guard(lock_);
        count_ = overflow_ = 0;
        active_.store(++serial_);
        return serial_;
    }

    Word active() const { return active_.load(std::memory_order_relaxed); }

    void add(Word token, Event event)
    {
        std::lock_guard guard(lock_);
        if (!token || token != active()) return;
        if (count_ < events_.size())
            events_[count_++] = event;
        else
            ++overflow_;
    }

    /* A sparse comparison in GPU completion order. A fresh baseline is
     * unknown, and the fingerprint itself never leaves the process. */
    void compare(Word token, Word frame, Word fingerprint, Word now)
    {
        Word change = 2;
        {
            std::lock_guard guard(lock_);
            if (!token || token != active()) return;
            if (known_) change = fingerprint != previous_;
            previous_ = fingerprint;
            known_ = true;
        }
        add(token, {3, now, frame, change});
    }

    template <class Export>
    void finish(Export exportEvents)
    {
        std::lock_guard guard(lock_);
        active_.store(0);
        exportEvents(std::span<const Event>(events_.data(), count_), overflow_);
    }

private:
    std::atomic_bool spaced_ {};
    std::mutex lock_;
    std::atomic<Word> active_ {};
    Word serial_ {}, overflow_ {}, previous_ {};
    bool known_ {};
    std::size_t count_ {};
    std::array<Event, 32768> events_;
};

#if defined(UML_TRANSITION_TRACE)
inline TransitionTrace& transitionTrace()
{
    static auto* trace = new TransitionTrace;
    return *trace;
}
#endif

} // namespace uml::gpu
