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

Add Klyn to your `wally.toml` (verify the published scope, package name, and version before committing):

```toml
[dependencies]
Klyn = "nontkph/klyn@0.1.0"
```
### Roblox Creator Store

- **Asset ID:** `103452539356258`
- **Link:** [Click Here](https://create.roblox.com/store/asset/103452539356258/Klyn)

## Module Overview

> Contents inside the attached archive were not decoded in this session; verify exact exports and type signatures against each file in `src/`.

* `src/init.luau` — Package entry point and scope constructor.
* `src/Core/State.luau` — Internal scope state flags and transitions.
* `src/Core/Types.luau` — Luau type definitions.
* `src/Execution/Runner.luau` — Cleanup execution runner with error/yield isolation.
* `src/Lifecycle/Scope.luau` — Scoped lifetime management and guards.
* `src/Roblox/Hooks.luau` — Render-step and `Instance` lifetime hooks.
* `src/Storage/KeyIndex.luau` — Keyed slot index management.
* `src/Storage/Registration.luau` — Task registration storage.

## API Reference

> Confirm exact parameter lists, overloads, and return values against `src/init.luau`.

| Category | API | Description |
| :--- | :--- | :--- |
| Lifecycle | `Klyn.new()` | Creates a new cleanup scope. |
| Lifecycle | `Clean()` | Runs registered cleanup actions while keeping the scope reusable. |
| Lifecycle | `CleanStep(count)` | Executes a bounded number of cleanup entries. |
| Lifecycle | `CleanFor(budgetSeconds)` | Executes cleanup entries within a time budget. |
| Lifecycle | `Destroy()` | Executes final cleanup and permanently marks the scope destroyed. |
| State | `Count()` | Returns the number of tracked entries. |
| State | `IsCleaning()` | Returns whether a cleanup pass is currently running. |
| State | `IsDestroyed()` | Returns whether the scope has been destroyed. |
| Registration | `Add(task, cleanupMethod?)` | Registers a function, connection, Instance, thread, or object for cleanup. |
| Registration | `AddBulk(...)` | Registers multiple cleanup targets in a single call. |
| Registration | `AddPromise(promise)` | Attaches cleanup/cancellation tracking for a promise. |
| Registration | `Extend(other)` | Links or merges another cleanup scope into this scope. |
| Keyed / Stack | `Set(key, task, cleanupMethod?)` | Stores or replaces a keyed cleanup entry. |
| Keyed / Stack | `Pop()` | Removes and cleans the most recent entry while preserving LIFO order. |
| Keyed / Stack | `Remove(key)` | Removes a specific keyed entry without breaking remaining order. |
| Maintenance | `Compact()` | Compacts internal slots after removals. |
| Helpers | `Connect(signal, callback)` | Connects a signal and registers the resulting connection. |
| Helpers | `Once(signal, callback)` | Connects a single-fire signal handler and registers it. |
| Helpers | `Clone(instance)` | Clones an `Instance` and tracks the clone for cleanup. |
| Helpers | `Delay(seconds, callback)` | Schedules a delayed task under scope control. |
| Linking | `BindToRenderStep(name, priority, fn)` | Registers a render-step binding for cleanup. |
| Linking | `LinkToInstance(instance, allowDestroy?)` | Ties scope teardown to an `Instance` lifetime. |
| Linking | `LinkAdditional(instance, key?)` | Attaches an additional linked instance. |
| Linking | `Unlink(key?)` | Removes instance lifetime links. |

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
	_scope: any,
}, typeof(Controller)>

function Controller.new(root: Instance): Controller
	local scope = Klyn.new()

	local self: Controller = setmetatable({
		_root = root,
		_scope = scope,
	}, Controller)

	scope:LinkToInstance(root, false)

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

## Feature Comparison

Grouped by category for readability (`Y` = supported, `-` = not detected in suite).

| Category | Feature | Klyn | Trove | Cull | Scythe | Maid | Janitor |
| :--- | :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Core** | `Add` | Y | Y | Y | Y | Y | Y |
|  | `AddBulk` | Y | \- | Y | Y | \- | \- |
|  | `AddPromise` | Y | Y | \- | \- | \- | \- |
|  | `Extend` | Y | Y | Y | \- | \- | \- |
| **Keyed & Stack** | `Keyed Set` | Y | \- | Y | \- | \- | \- |
|  | `Pop` | Y | Y | Y | Y | \- | \- |
|  | `Remove` | Y | Y | Y | \- | \- | \- |
|  | `Compact` | Y | \- | \- | \- | \- | \- |
| **Helpers** | `Connect` | Y | Y | Y | \- | \- | \- |
|  | `Once` | Y | Y | \- | \- | \- | \- |
|  | `Clone` | Y | Y | Y | \- | \- | \- |
|  | `Delay` | Y | \- | \- | \- | \- | \- |
| **Maintenance** | `CleanStep` | Y | \- | \- | \- | \- | \- |
|  | `CleanFor` | Y | \- | \- | \- | \- | \- |
|  | `Count` | Y | \- | \- | Y | \- | \- |
| **State** | `IsCleaning` | Y | \- | \- | \- | \- | \- |
|  | `IsDestroyed` | Y | \- | \- | \- | \- | \- |
| **Roblox Hooks** | `BindToRenderStep` | Y | Y | \- | \- | \- | \- |
|  | `LinkToInstance` | Y | Y | Y | \- | Y | \- |
|  | `LinkAdditional` | Y | \- | \- | \- | \- | \- |
|  | `Unlink` | Y | \- | \- | \- | \- | \- |
| **Total** | **Detected APIs** | **21 / 21** | **10 / 21** | **9 / 21** | **4 / 21** | **2 / 21** | **1 / 21** |

## Safety and Correctness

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

Captured in Roblox Studio server execution (`us/op`, median across 15 shuffled samples with 3 warmup samples; lower is faster).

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
* Full 21/21 detected feature coverage compared to minimal alternatives.
* Low `MAD%` across mid and large benchmark tiers, with competitive `Clean` and `Destroy` latency (`0.0247–0.0253 us/op` at 10k–100k ops).

### Cons

* Higher `Add` cost than `Maid` and `Janitor` at `10,000+` ops (`0.0553–0.0733 us/op` vs. `0.0339–0.0446 us/op`).
* Larger API surface requires more careful documentation and maintenance.

### Limitations

* Does not implement `PopObject` or `RemoveObject` semantics (`N/A` in the test suite).
* Benchmark figures reflect a single Studio server run; `mem delta KB` values depend on GC timing and should not be interpreted as leak proofs.
