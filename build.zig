const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const mod = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    const znetw_dep = b.dependency("znetw", .{});
    mod.addImport("znetw", znetw_dep.module("znetw"));

    const exe = b.addExecutable(.{
        .name = "brdc_bacon",
        .root_module = mod,
    });

    const check_step = b.step("check", "check if app compiles");
    check_step.dependOn(&exe.step);

    b.installArtifact(exe);

    const run_step = b.step("run", "run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());

    if (b.args) |args| {
        run_cmd.addArgs(args);
    }

    const header = b.addInstallHeaderFile(b.path("c_include/brdc_bacon.h"), "brdc_bacon.h");
    b.getInstallStep().dependOn(&header.step);

    const lib_mod = b.createModule(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    lib_mod.addImport("znetw", znetw_dep.module("znetw"));

    const lib_static = b.addLibrary(.{
        .name = "brdc_bacon",
        .root_module = lib_mod,
        .linkage = .static,
    });

    b.installArtifact(lib_static);

    const lib_dynamic = b.addLibrary(.{
        .name = "brdc_bacon",
        .root_module = lib_mod,
        .linkage = .dynamic,
    });

    b.installArtifact(lib_dynamic);

    const mod_tests = b.addTest(.{
        .root_module = lib_mod,
    });

    const run_mod_tests = b.addRunArtifact(mod_tests);

    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });

    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "run tests");
    test_step.dependOn(&run_mod_tests.step);
    test_step.dependOn(&run_exe_tests.step);
}
