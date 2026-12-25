# Klyn

Scoped resource-cleanup and lifetime-management library for Roblox Luau with strict LIFO teardown, error/yield isolation, and explicit lifecycle guards.

> **AI Disclosure:** AI was used during the final stages of refactoring, review, and code polish. If you do not support AI-assisted development, this repository may not fit your requirements.

## Why Klyn

Existing Roblox cleanup utilities often force a trade-off between ergonomics, ordering guarantees, and fault isolation. Klyn is built to keep teardown deterministic while protecting scope state:

* **Deterministic ordering:** Enforces strict LIFO cleanup and preserves order across `Pop` and `Remove` operations.
* **Fault and yield isolation:** Errors or yields inside one disposer do not abort remaining cleanup work or corrupt scope state.
* **Explicit lifecycle guards:** Separates active scopes, in-progress cleanup (`IsCleaning`), and permanently disposed scopes (`IsDestroyed`).
* **Operational breadth:** Combines keyed replacement, stepped/budgeted passes (`CleanStep`, `CleanFor`), compaction, render-step hooks, and instance-linked lifetimes.

## Design Philosophy

This library isn't meant to replace or be objectively "better" than existing tools like `Maid`, `Janitor`, `Trove`, or `Cull`. Every cleanup library makes different trade-offs—some optimize for minimal overhead and raw speed, while others focus on simplicity.
Klyn was designed to stay **reasonably fast** for real-world workloads while putting a heavier emphasis on **safety and predictability**: strict LIFO teardown, error and yield isolation, and explicit guards against common lifecycle bugs. Choose the tool that best fits your project's priorities.


## Installation

### Wally

Add Klyn to your `wally.toml`:

```toml
[dependencies]
Klyn = "nontkph/klyn@0.1.2"
```
### Roblox Creator Store

- **Asset ID:** `103452539356258`
- **Link:** [Click Here](https://create.roblox.com/store/asset/103452539356258/Klyn)

## Module Overview

* `src/init.luau` — Package entry point and scope constructor.
* `src/Core/State.luau` — Internal scope state flags and transitions.
* `src/Core/Types.luau` — Luau type definitions.
* `src/Execution/Runner.luau` — Cleanup execution runner with error/yield isolation.
* `src/Lifecycle/Scope.luau` — Scoped lifetime management and guards.
* `src/Roblox/Hooks.luau` — Render-step and `Instance` lifetime hooks.
* `src/Storage/KeyIndex.luau` — Keyed slot index management.
* `src/Storage/Registration.luau` — Task registration storage.

## API Reference

| Category | API | Description |
| :--- | :--- | :--- |
| Lifecycle | `Klyn.new(capacity?)` | Creates a new cleanup scope. |
| Lifecycle | `Clean()` | Runs registered cleanup actions while keeping the scope reusable. |
| Lifecycle | `CleanStep(count)` | Processes up to the specified number of slots; returns whether cleanup is complete. |
| Lifecycle | `CleanFor(milliseconds)` | Executes cleanup entries within a millisecond budget; returns whether cleanup is complete. |
| Lifecycle | `Destroy()` | Executes final cleanup and permanently marks the scope destroyed. |
| State | `Count()` | Returns the number of tracked entries. |
| State | `IsCleaning()` | Returns whether cleanup is running or paused. |
| State | `IsDestroyed()` | Returns whether the scope has been destroyed. |
| Registration | `Add(task, method?, key?)` | Registers a task and returns it. Uses automatic cleanup unless a method name or callback is supplied; optionally assigns a key. |
| Registration | `AddWith(task, method, key?)` | Registers explicit cleanup; retained for backward compatibility. |
| Registration | `AddArray(tasks)` | Registers a dense array of automatic cleanup tasks. |
| Registration | `AddBulk(...)` | Registers multiple cleanup targets in a single call. |
| Registration | `AddPromise(promise)` | Registers the promise and calls its cancel method during cleanup. |
| Registration | `Extend(capacity?)` | Creates and returns a child scope owned by this scope. |
| Keyed / Stack | `Set(key, task)` | Stores or replaces a keyed cleanup entry. |
| Keyed / Stack | `Replace(key, task)` | Alias of `Set`. |
| Keyed / Stack | `Get(key)` | Returns the keyed task or nil. |
| Keyed / Stack | `Has(key)` | Returns whether a key is registered. |
| Keyed / Stack | `Pop(key)` | Detaches and returns a keyed task without cleaning it; returns nil if missing. |
| Keyed / Stack | `Remove(key)` | Removes and cleans a keyed entry; returns whether it existed. |
| Maintenance | `Klyn.ClearCache()` | Releases shared cleanup caches. |
| Maintenance | `Compact()` | Compacts internal slots after removals. |
| Helpers | `Connect(signal, callback)` | Connects a signal and registers the resulting connection. |
| Helpers | `Once(signal, callback)` | Connects a single-fire signal handler and registers it. |
| Helpers | `Clone(instance)` | Clones an `Instance` and tracks the clone for cleanup. |
| Helpers | `Delay(seconds, callback)` | Schedules a delayed task under scope control. |
| Linking | `BindToRenderStep(name, priority, fn)` | Registers a render-step binding for cleanup. |
| Linking | `LinkToInstance(instance)` | Ties scope teardown to an `Instance` lifetime. |
| Linking | `LinkAdditional(instance)` | Attaches an additional linked instance. |
| Linking | `Unlink()` | Disconnects all instance lifetime links. |

### Cleanup methods

Automatic table cleanup checks `Disconnect`, `Destroy`, then `destroy`. Explicit method names or callbacks bypass automatic method lookup. Use an explicit method for strict-metatable objects that do not expose the default methods.

```lua
scope:Add(part)
scope:Add(signal, "DisconnectAll")
scope:Add(object, function(target)
    target:Dispose()
end)
scope:Add(part, nil, "Part")
scope:Add(signal, "DisconnectAll", "Signal")
```

### Runtime API

`Klyn.Runtime.Create(capacity?)` returns a handle. The runtime exposes the same scope operations as functions accepting the handle as their first argument (for example, `Klyn.Runtime.Add(handle, task, method?, key?)` and `Klyn.Runtime.Destroy(handle)`). `Runtime.Extend(handle, capacity?)` returns a child handle.

## Usage

### Simple Example

```lua
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Klyn = require(ReplicatedStorage.Packages.Klyn)

local scope = Klyn.new()

local part = Instance.new("Part")
part.Parent = workspace
scope:Add(part)

local conn = part.Touched:Connect(function(hit)
	print(hit.Name)
end)
scope:Add(conn)

task.delay(5, function()
	scope:Destroy()
end)
```

### Advanced Example

```lua
--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Klyn = require(ReplicatedStorage.Packages.Klyn)

local Controller = {}
Controller.__index = Controller

export type Controller = setmetatable<{
	_root: Instance,
	_scope: Klyn.Klyn,
}, typeof(Controller)>

function Controller.new(root: Instance): Controller
	local scope = Klyn.new()

	local self: Controller = setmetatable({
		_root = root,
		_scope = scope,
	}, Controller)

	scope:LinkToInstance(root)

	scope:Add(task.spawn(function()
		while true do
			task.wait(1)
		end
	end))

	scope:Add(function()
		-- Deterministic teardown hook
	end)

	return self
end

function Controller:Reset()
	self._scope:Clean()
	self._scope:Compact()
end

function Controller:Destroy()
	self._scope:Destroy()
end

return Controller
```

## Safety and Correctness

Historical results from the previous implementation, before the v0.1.2 Add API update. These are not fresh v0.1.2 verification results.

| Test | Klyn | Cull | Trove | Janitor | Scythe | Maid |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| Function Cleanup | PASS | PASS | PASS | PASS | PASS | PASS |
| Object Cleanup | PASS | PASS | PASS | PASS | PASS | PASS |
| Instance Cleanup | PASS | PASS | PASS | PASS | PASS | PASS |
| Connection Cleanup | PASS | PASS | PASS | PASS | PASS | PASS |
| Thread Cleanup | PASS | PASS | PASS | PASS | PASS | PASS |
| Custom Method | PASS | PASS | PASS | N/A | N/A | N/A |
| Strict LIFO | PASS | FAIL | FAIL | PASS | PASS | FAIL |
| Pop Preserves Order | PASS | FAIL | N/A | N/A | N/A | N/A |
| Remove Preserves Order | PASS | FAIL | N/A | N/A | N/A | N/A |
| Key Replacement | PASS | FAIL | N/A | N/A | N/A | N/A |
| Missing Key | PASS | PASS | N/A | N/A | N/A | N/A |
| Compaction Integrity | PASS | FAIL | N/A | N/A | N/A | N/A |
| Error Isolation | PASS | PASS | PASS | PASS | FAIL | PASS |
| Multiple Errors | PASS | PASS | FAIL | PASS | FAIL | FAIL |
| Yield Isolation | PASS | FAIL | FAIL | FAIL | FAIL | FAIL |
| Multiple Yields | PASS | FAIL | FAIL | FAIL | FAIL | FAIL |
| Clean During Clean | PASS | PASS | PASS | PASS | PASS | PASS |
| Destroy During Clean | PASS | PASS | PASS | FAIL | PASS | PASS |
| Nested Cleaner | PASS | PASS | PASS | PASS | PASS | PASS |
| Double Clean | PASS | PASS | PASS | PASS | PASS | PASS |
| Double Destroy | PASS | FAIL | FAIL | FAIL | FAIL | PASS |
| Add After Destroy Rejected | PASS | PASS | FAIL | FAIL | PASS | FAIL |
| Reuse After Clean | PASS | PASS | PASS | PASS | PASS | PASS |
| Destroy Cleans All | PASS | PASS | PASS | PASS | PASS | PASS |
| PopObject Semantics | N/A | N/A | PASS | N/A | PASS | N/A |
| RemoveObject Semantics | N/A | N/A | PASS | N/A | N/A | N/A |

### Overall Summary

| Library | Wins | Pass | Fail | N/A | Invalid | Features | Pass Rate |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Klyn | 60 | 24 | 0 | 2 | 0 | 21 | 100.0% |
| Trove | 3 | 16 | 5 | 5 | 0 | 10 | 76.2% |
| Scythe | 0 | 14 | 5 | 7 | 0 | 4 | 73.7% |
| Janitor | 20 | 13 | 5 | 8 | 0 | 1 | 72.2% |
| Maid | 159 | 13 | 5 | 8 | 0 | 2 | 72.2% |
| Cull | 22 | 16 | 8 | 2 | 27 | 9 | 66.7% |

## Benchmark Results

Historical results recorded before v0.1.2. Captured in Roblox Studio server execution (`us/op`, median across 15 shuffled samples with 3 warmup samples; lower is faster).

### Tier 100 ops

| Module | Add med | MAD% | Clean med | MAD% | Dest med | MAD% |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| Maid | 0.0390 | 10.3% | 0.0250 | 4.0% | 0.0250 | 0.0% |
| Klyn | 0.0520 | 1.9% | 0.0300 | 3.3% | 0.0290 | 3.4% |
| Janitor | 0.0460 | 2.2% | 0.0530 | 1.9% | 0.0520 | 1.9% |
| Cull | 0.1010 | 12.9% | 0.0260 | 3.8% | 0.0270 | 3.7% |
| Trove | 0.1480 | 22.3% | 0.0320 | 3.1% | 0.0320 | 0.0% |
| Scythe | 0.1370 | 0.7% | 0.0500 | 0.0% | 0.0470 | 2.1% |

### Tier 10,000 ops

| Module | Add med | MAD% | Clean med | MAD% | Dest med | MAD% |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| Maid | 0.0339 | 2.5% | 0.0232 | 1.0% | 0.0232 | 0.4% |
| Klyn | 0.0553 | 1.5% | 0.0247 | 0.3% | 0.0248 | 0.5% |
| Cull | 0.0854 | 2.1% | 0.0230 | 0.3% | 0.0231 | 0.6% |
| Janitor | 0.0420 | 3.8% | 0.0484 | 0.6% | 0.0484 | 0.3% |
| Trove | 0.1227 | 1.8% | 0.0300 | 0.3% | 0.0299 | 0.3% |
| Scythe | 0.1393 | 0.7% | 0.0462 | 0.5% | 0.0440 | 0.5% |

### Tier 100,000 ops

| Module | Add med | MAD% | Clean med | MAD% | Dest med | MAD% |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| Maid | 0.0346 | 2.9% | 0.0238 | 1.5% | 0.0235 | 0.8% |
| Klyn | 0.0733 | 4.5% | 0.0253 | 2.0% | 0.0250 | 1.1% |
| Janitor | 0.0446 | 3.8% | 0.0498 | 2.6% | 0.0494 | 1.0% |
| Cull | 0.1041 | 4.9% | 0.0236 | 1.9% | 0.0235 | 1.0% |
| Trove | 0.1603 | 5.5% | 0.0341 | 0.9% | 0.0338 | 1.2% |
| Scythe | 0.1663 | 4.9% | 0.0476 | 2.2% | 0.0450 | 1.5% |

### Frame and Memory Churn (4 scopes/frame x 256 items, 5.0s)

| Module | med dt ms | p95 dt ms | mem delta KB |
| :--- | ---: | ---: | ---: |
| Klyn | 4.007 | 5.064 | 1469.0 |
| Trove | 4.008 | 5.442 | \-49085.0 |
| Cull | 4.007 | 5.031 | \-148.0 |
| Janitor | 4.010 | 5.038 | 188.0 |
| Scythe | 4.006 | 5.032 | \-132.0 |
| Maid | 4.011 | 5.125 | \-52.0 |

> **Note on `mem delta KB`:** `gcinfo()` captures heap snapshots before and after each 5-second window. Negative drops (such as Trove's `-49085.0 KB`) occur when a GC cycle triggers mid-window, while positive values reflect uncollected heap allocations at the end of the run rather than guaranteed memory leaks.

## Pros, Cons, and Limitations

### Pros

* 100.0% pass rate (24/24 applicable safety checks) with strict LIFO ordering plus error and yield isolation.
* Low `MAD%` across mid and large benchmark tiers, with competitive `Clean` and `Destroy` latency (`0.0247–0.0253 us/op` at 10k–100k ops).

### Cons

* Higher `Add` cost than `Maid` and `Janitor` at `10,000+` ops (`0.0553–0.0733 us/op` vs. `0.0339–0.0446 us/op`).
* Larger API surface requires more careful documentation and maintenance.

### Limitations

* Automatic method discovery may fail on strict metatables that throw for missing members. Specify the cleanup method explicitly in these cases.
* Does not implement `PopObject` or `RemoveObject` semantics (`N/A` in the test suite).
* Benchmark figures reflect a single Studio server run; `mem delta KB` values depend on GC timing and should not be interpreted as leak proofs.
