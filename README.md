# Klyn

Cleanup scopes for Roblox instances, connections, threads, callbacks and custom resources. By nontkph_40404.

## Usage

```lua
local Klyn = require(game.ReplicatedStorage.Klyn)
local scope: Klyn.Klyn = Klyn.new()
scope:Add(Instance.new("Folder"))
scope:Connect(workspace.ChildAdded, print)
scope:Set("timer", task.delay(10, function() end))
scope:Remove("timer")
scope:Clean() -- reusable
scope:Destroy() -- terminal
```

## API

- `new(capacity?)`, `ClearCache()`, `Runtime.Create(capacity?)`
- Registration: `Add`, `AddBulk`, `AddArray`, `AddWith`, `Set`, `Replace`
- Keys: `Get`, `Has`, `Pop` (no cleanup), `Remove` (cleanup), `Count`, `Compact`
- Lifecycle: `Clean`, `CleanStep`, `CleanFor`, `Destroy`, `IsCleaning`, `IsDestroyed`, `Extend`
- Roblox: `Clone`, `Connect`, `Once`, `Delay`, `LinkToInstance`, `Unlink`, `LinkAdditional`, `AddPromise`, `BindToRenderStep` (client only)

Cleanup is LIFO; errors and attempted yields are isolated. `CleanStep` and `CleanFor` return whether cleanup has completed. Time budgets are cooperative, not hard deadlines for individual callbacks.

## Development

Open `Klyn.project.json` with Argon. The project maps `src` to `ReplicatedStorage.Klyn` and only `Dev/Fully.server.luau` to the active server tests. Build with `argon build`.

Run the full suite alone in Studio. For the standalone GC diagnostic, disable Fully and copy `Tests/GC.server.luau` into ServerScriptService. For client coverage, copy `Tests/RenderStep.client.luau` into StarterPlayerScripts and run separately. A server-only report skips the client case. Intentional cleanup errors and yield warnings are expected in safety tests.

Wally package metadata: `nontkph/klyn` version `0.1.0` (publication not verified). Apache-2.0.

The source is based on the previously tested RC8; this renamed project must be retested in Studio before release.
