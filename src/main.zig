const std = @import("std");

pub fn main() !void {
    std.debug.print(
        "This broadcasting utility is currently only distributed as a library. For the exposed C ABI compliant functions, see c_include/brdc_bacon.h\n",
        .{},
    );
}
