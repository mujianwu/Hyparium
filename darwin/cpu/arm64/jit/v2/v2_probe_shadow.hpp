// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

/*
 * The shadows of a measurement build's table of indirect targets
 * (v2_indirect.hpp): what other tables would have served of the probes the
 * real one missed. Compiled only with UML_JIT_MEASUREMENT.
 *
 * Replay trained misses, retirements and clears. Hits do not promote a
 * way in the real table. The replica can therefore check both ways on every
 * training. The other tables describe this training stream only: a larger
 * direct-mapped table can itself miss on a hit of the real two-way table.
 */

#if UML_JIT_MEASUREMENT

#include "cpu/arm64/jit/v2/v2_indirect.hpp"

#include <array>
#include <cstddef>
#include <cstdint>
#include <unordered_map>

namespace uml::cpu::arm64::jit::v2 {

class ProbeShadow final {
public:
	struct Entry final {
		std::uint64_t key{};
		UnitId owner{};
		bool operator==(const Entry &) const = default;
	};
	struct Snapshot final {
		Entry primary;
		Entry alternate;
		Entry spill;
		bool operator==(const Snapshot &) const = default;
	};

	/* A full probe can displace an entry outside the probed pair. */
	[[nodiscard]] static Snapshot capture(const IndirectTable &table,
					      std::uint64_t target) noexcept
	{
		const auto read = [&](std::size_t slot) -> Entry {
			return {table.entries_[slot].key, table.owners_[slot]};
		};
		const auto primary = read(indirect_primary_slot(target));
		return {primary, read(indirect_alternate_slot(target)),
			primary.key ? read(indirect_alternate_slot(primary.key)) : Entry{}};
	}

	/* What each shadow held of the missed target before the training. */
	struct Verdict final {
		/* Two ways per set (4096 sets), a way chosen empty
		 * first and in turn after it. */
		bool two_way{};
		/* One way, twice the entries. */
		bool wide{};
		/* A table that forgets only what a retirement or a clearing makes it
		 * forget (no capacity). */
		bool any{};
		/* The replica of the real table did not hold what the real one did. */
		bool desync{};
		/* The key and owner evicted, if any, in the real table. */
		Entry displaced{};
	};

	/* A new key allocates in the unbounded table. The engine handles
	 * allocation failure at its own error boundary. */
	[[nodiscard]] Verdict miss(std::uint64_t target, std::uint64_t tag_bits,
				   UnitId owner, const Snapshot &before)
	{
		const auto key = target | tag_bits;
		auto &primary = replica_[indirect_primary_slot(target)];
		auto &alternate = replica_[indirect_alternate_slot(target)];
		auto &spill = replica_[indirect_alternate_slot(primary.key)];
		Verdict verdict;
		verdict.desync = before != Snapshot{primary, alternate,
						    primary.key ? spill : Entry{}};
		if (before.primary.key && before.primary.key != key &&
		    before.alternate.key && before.alternate.key != key)
			verdict.displaced = before.spill;

		if (primary.key == key) {
			primary.owner = owner;
		} else if (alternate.key == key) {
			alternate.owner = owner;
		} else if (!primary.key) {
			primary = {key, owner};
		} else if (!alternate.key) {
			alternate = {key, owner};
		} else {
			spill = primary;
			primary = {key, owner};
		}

		const auto wide = wide_index(target);
		const auto set = wide & (indirect_entry_count - 1U);
		verdict.any = every_.find(key) != every_.end();
		verdict.wide = wide_[wide].key == key;
		auto *ways = &two_[2U * set];
		const auto held = ways[0].key == key ? 0 : ways[1].key == key ? 1 : -1;
		verdict.two_way = held >= 0;

		every_[key] = owner;
		wide_[wide] = {key, owner};
		if (held >= 0) {
			ways[held].owner = owner;
		} else {
			unsigned way;
			if (ways[0].key == 0)
				way = 0;
			else if (ways[1].key == 0)
				way = 1;
			else {
				way = toggle_[set];
				toggle_[set] = static_cast<std::uint8_t>(way ^ 1U);
			}
			ways[way] = {key, owner};
		}
		return verdict;
	}

	/* Forgets what units `dead` names (a retirement). */
	template <typename Dead>
	void retire(Dead &&dead) noexcept
	{
		const auto sweep = [&](Entry &entry) noexcept {
			if (entry.key != 0 && dead(entry.owner))
				entry = {};
		};
		for (auto &entry : replica_)
			sweep(entry);
		for (auto &entry : wide_)
			sweep(entry);
		for (auto &entry : two_)
			sweep(entry);
		for (auto item = every_.begin(); item != every_.end();) {
			if (dead(item->second))
				item = every_.erase(item);
			else
				++item;
		}
	}

	/* Forgets everything (the table was cleared). The dispatcher runs on a
	 * small stack: no table is assigned from a temporary. */
	void clear() noexcept
	{
		replica_.fill({});
		wide_.fill({});
		two_.fill({});
		toggle_.fill(0);
		every_.clear();
	}

private:
	[[nodiscard]] static constexpr std::size_t wide_index(
		std::uint64_t target) noexcept
	{
		return static_cast<std::size_t>(
			((target ^ (target >> indirect_fold_shift)) >> indirect_index_shift) &
			(2U * indirect_entry_count - 1U));
	}

	std::array<Entry, indirect_entry_count> replica_{};
	std::array<Entry, 2U * indirect_entry_count> wide_{};
	std::array<Entry, 2U * indirect_entry_count> two_{};
	std::array<std::uint8_t, indirect_entry_count> toggle_{};
	std::unordered_map<std::uint64_t, UnitId> every_;
};

} // namespace uml::cpu::arm64::jit::v2

#endif
