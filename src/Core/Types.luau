-- Public Types
export type Key = string | number | boolean | Instance | {}
export type Task =
	Instance
	| RBXScriptConnection
	| thread
	| (() -> ())
	| { read Destroy: (never) -> () }
	| { read Disconnect: (never) -> () }
	| { read destroy: (never) -> () }

export type CleanupMethod<T> = string | ((T) -> ())
export type Klyn = {
	Add: (<T>(self: Klyn, object: Task & T, method: nil?, key: Key?) -> T)
		& (<T>(self: Klyn, object: T, method: string, key: Key?) -> T)
		& (<T>(self: Klyn, object: T, method: (T) -> (), key: Key?) -> T),
	AddBulk: (self: Klyn, ...Task) -> (),
	AddArray: (self: Klyn, objects: { read [number]: Task }) -> (),
	AddWith: (<T>(self: Klyn, object: T, method: string, key: Key?) -> T)
		& (<T>(self: Klyn, object: T, method: (T) -> (), key: Key?) -> T),
	Set: <T>(self: Klyn, key: Key, object: Task & T) -> T,
	Get: (self: Klyn, key: Key) -> unknown,
	Has: (self: Klyn, key: Key) -> boolean,
	Pop: (self: Klyn, key: Key) -> unknown,
	Remove: (self: Klyn, key: Key) -> boolean,
	Count: (self: Klyn) -> number,
	Compact: (self: Klyn) -> number,
	Clean: (self: Klyn) -> (),
	CleanFor: (self: Klyn, milliseconds: number) -> boolean,
	CleanStep: (self: Klyn, maxSlots: number) -> boolean,
	Destroy: (self: Klyn) -> (),
	IsCleaning: (self: Klyn) -> boolean,
	IsDestroyed: (self: Klyn) -> boolean,
	Extend: (self: Klyn, capacity: number?) -> Klyn,
	Clone: <T>(self: Klyn, object: T & Instance) -> T,
	Connect: <A...>(self: Klyn, signal: RBXScriptSignal, callback: (A...) -> ()) -> RBXScriptConnection,
	Once: <A...>(self: Klyn, signal: RBXScriptSignal, callback: (A...) -> ()) -> RBXScriptConnection,
	Delay: (self: Klyn, seconds: number, callback: () -> ()) -> thread,
	LinkToInstance: (self: Klyn, instance: Instance) -> RBXScriptConnection,
	Unlink: (self: Klyn) -> (),
	LinkAdditional: (self: Klyn, instance: Instance) -> RBXScriptConnection,
	Replace: <T>(self: Klyn, key: Key, object: Task & T) -> T,
	AddPromise: <T>(self: Klyn, promise: T & { read cancel: (never) -> () }) -> T,
	BindToRenderStep: (self: Klyn, name: string, priority: number, callback: (number) -> ()) -> (),
}

-- Runtime Types
export type Handle = { read _state: number }
export type Runtime = {
	Create: (capacity: number?) -> Handle,
	Add: (<T>(self: Handle, object: Task & T, method: nil?, key: Key?) -> T)
		& (<T>(self: Handle, object: T, method: string, key: Key?) -> T)
		& (<T>(self: Handle, object: T, method: (T) -> (), key: Key?) -> T),
	AddBulk: (self: Handle, ...Task) -> (),
	AddArray: (self: Handle, objects: { read [number]: Task }) -> (),
	AddWith: (<T>(self: Handle, object: T, method: string, key: Key?) -> T)
		& (<T>(self: Handle, object: T, method: (T) -> (), key: Key?) -> T),
	Set: <T>(self: Handle, key: Key, object: Task & T) -> T,
	Get: (self: Handle, key: Key) -> unknown,
	Has: (self: Handle, key: Key) -> boolean,
	Pop: (self: Handle, key: Key) -> unknown,
	Remove: (self: Handle, key: Key) -> boolean,
	Count: (self: Handle) -> number,
	Compact: (self: Handle) -> number,
	Clean: (self: Handle) -> (),
	CleanFor: (self: Handle, milliseconds: number) -> boolean,
	CleanStep: (self: Handle, maxSlots: number) -> boolean,
	Destroy: (self: Handle) -> (),
	IsCleaning: (self: Handle) -> boolean,
	IsDestroyed: (self: Handle) -> boolean,
	Extend: (self: Handle, capacity: number?) -> Handle,
	Clone: <T>(self: Handle, object: T & Instance) -> T,
	Connect: <A...>(self: Handle, signal: RBXScriptSignal, callback: (A...) -> ()) -> RBXScriptConnection,
	Once: <A...>(self: Handle, signal: RBXScriptSignal, callback: (A...) -> ()) -> RBXScriptConnection,
	Delay: (self: Handle, seconds: number, callback: () -> ()) -> thread,
	LinkToInstance: (self: Handle, instance: Instance) -> RBXScriptConnection,
	Unlink: (self: Handle) -> (),
	LinkAdditional: (self: Handle, instance: Instance) -> RBXScriptConnection,
	Replace: <T>(self: Handle, key: Key, object: Task & T) -> T,
	AddPromise: <T>(self: Handle, promise: T & { read cancel: (never) -> () }) -> T,
	BindToRenderStep: (self: Handle, name: string, priority: number, callback: (number) -> ()) -> (),
}

-- Internal Types
export type Meta = {
	Index: { [Key]: number },
	Values: { [number]: any }?,
	Custom: { [any]: boolean? }?,
}

export type Internal = {
	_items: { any } | false | nil,
	_cursor: number,
	_attached: boolean?,
	_state: number,
	_holes: number?,
	_capacity: number?,
	_buffer: ("large" | "huge" | "reserved")?,
	_meta: Meta?,
	_pending: { any }?,
	_owner: { scope: Internal }?,
	_link: RBXScriptConnection?,
	_links: { [RBXScriptConnection]: boolean? }?,
}

return table.freeze({})
