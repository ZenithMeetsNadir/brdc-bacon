const std = @import("std");
const znetw = @import("znetw");

const AtomicBool = std.atomic.Value(bool);

pub const std_options = std.Options{
    .logFn = log,
};

var initialized: AtomicBool = .init(false);
var gpa = std.heap.DebugAllocator(.{}).init;
var allocator: std.mem.Allocator = undefined;

var enable_logging: bool = false;

var error_msg: [256]u8 = undefined;
var error_lock: std.Thread.Mutex = .{};
const not_initialized_err = "library not initialized - call brdc_init() first";

var servers: std.ArrayList(znetw.UdpServer) = .empty;
var server_lock: std.Thread.Mutex = .{};

const Sid = u16;

fn log(comptime level: std.log.Level, comptime scope: @Type(.enum_literal), comptime format: []const u8, args: anytype) void {
    if (enable_logging)
        std.log.defaultLog(level, scope, format, args);
}

pub fn main() !void {
    std.debug.print(
        "This broadcasting utility is currently only distributed as a library. For the exposed C ABI compliant functions, see c_include/brdc_bacon.h\n",
        .{},
    );
}

fn init() void {
    if (initialized.load(.acquire))
        return;

    initialized.store(true, .release);

    allocator = gpa.allocator();
    setError("success");
}

fn deinit() void {
    if (!initialized.load(.acquire))
        return;

    initialized.store(false, .release);

    server_lock.lock();
    defer server_lock.unlock();

    servers.deinit(allocator);

    _ = gpa.deinit();
}

fn setErrorOffset(err: []const u8, offset: usize) void {
    error_lock.lock();
    defer error_lock.unlock();

    if (err.len - 1 + offset > error_msg.len)
        return;

    std.mem.copyForwards(u8, error_msg[offset .. offset + err.len], err);
    error_msg[offset + err.len] = 0;
}

fn setError(err: []const u8) void {
    setErrorOffset(err, 0);
}

const BroadcastMsgError = error{
    NotInitialized,
    MaxServersReached,
    BroadcastEnableFailed,
} || std.Thread.SpawnError || znetw.UdpServer.ServerOpenError;

fn startBroadcast(port: u16, msg: []const u8) BroadcastMsgError!Sid {
    if (!initialized.load(.acquire))
        return BroadcastMsgError.NotInitialized;

    server_lock.lock();
    defer server_lock.unlock();

    const sid_usize = servers.items.len + 1;
    if (sid_usize > std.math.maxInt(Sid))
        return BroadcastMsgError.MaxServersReached;

    const sid: Sid = @truncate(sid_usize);
    const server = servers.addOne(allocator) catch return BroadcastMsgError.MaxServersReached;
    errdefer _ = servers.pop();

    server.* = try znetw.UdpServer.open("0.0.0.0", port, true, null, allocator);
    errdefer server.close();

    server.enableBroadcast() catch return BroadcastMsgError.BroadcastEnableFailed;

    const BrdcastLoop = struct {
        port: u16,
        msg: []const u8,
        server: *const znetw.UdpServer,

        pub fn run(self: @This()) void {
            const ip4 = std.net.Ip4Address.parse("255.255.255.255", self.port) catch unreachable;
            while (self.server.bound.load(.acquire)) {
                std.Thread.sleep(std.time.ns_per_s);
                self.server.sendTo(ip4, self.msg) catch continue;
            }
        }
    };

    const th = try std.Thread.spawn(.{}, BrdcastLoop.run, .{BrdcastLoop{
        .port = port,
        .msg = msg,
        .server = server,
    }});

    th.detach();

    return sid;
}

fn stopBroadcast(sid: Sid) void {
    if (!initialized.load(.acquire)) {
        setError(not_initialized_err);
        return;
    }

    if (sid == 0) {
        setError("invalid server id");
        return;
    }

    server_lock.lock();
    defer server_lock.unlock();

    servers.items[sid - 1].close();
}

export fn brdc_init() callconv(.c) u8 {
    init();
    return 1;
}

export fn brdc_deinit() callconv(.c) void {
    deinit();
}

export fn brdc_enableLogging() callconv(.c) void {
    enable_logging = true;
}

export fn brdc_getError() callconv(.c) [*c]const u8 {
    if (!initialized.load(.acquire)) {
        setError(not_initialized_err);
        return null;
    }

    return &error_msg;
}

export fn brdc_startBrdcast(port: u16, msg: [*c]const u8, msg_len: usize) callconv(.c) Sid {
    if (msg == null) {
        setError("message pointer is null");
        return 0;
    }

    const msg_slice = msg[0..msg_len];
    return startBroadcast(port, msg_slice) catch |err| {
        setError(switch (err) {
            BroadcastMsgError.NotInitialized => not_initialized_err,
            BroadcastMsgError.BroadcastEnableFailed => "failed to enable broadcasting on socket",
            else => blk: {
                const err_str = "unexpected error occurred: ";
                setErrorOffset(err_str, 0);
                setErrorOffset(@errorName(err), err_str.len);
                break :blk error_msg[0..std.mem.len(@as([*:0]const u8, @ptrCast(&error_msg)))];
            },
        });

        return 0;
    };
}

export fn brdc_stopBrdcast(sid: Sid) callconv(.c) void {
    stopBroadcast(sid);
}
