const std = @import("std");
const print = std.debug.print;

const COUNTER_FILE = "counter.txt";
const LOG_FILE = "counter_log.txt";

fn readCounter(allocator: std.mem.Allocator) !i64 {
    const file = std.fs.cwd().openFile(COUNTER_FILE, .{}) catch |err| switch (err) {
        error.FileNotFound => {
            print("Counter file not found, staring with 0\n", .{});
            return 0;
        },
        else => return err,
    };
    defer file.close();

    const file_size = try file.getEndPos();
    if (file_size == 0) return 0;

    const contents = try file.readToEndAlloc(allocator, file_size);
    defer allocator.free(contents);

    const trimmed = std.mem.trim(u8, contents, "\t\r\n ");
    if (trimmed.len == 0) return 0;

    return std.fmt.parseInt(i64, trimmed, 10) catch 0;
}

fn writeCounter(value: i64) !void {
    const file = try std.fs.cwd().createFile(COUNTER_FILE, .{});
    defer file.close();

    const writer = file.writer();
    try writer.print("{d}\n", .{value});
}

fn logOperation(operation: []const u8, amount: i64, new_value: i64) !void {
    const file = std.fs.cwd().openFile(LOG_FILE, .{ .mode = .write_only }) catch |err| switch (err) {
        error.FileNotFound => try std.fs.cwd().createFile(LOG_FILE, .{}),
        else => return err,
    };
    defer file.close();

    try file.seekTo(try file.getEndPos());

    const timestamp = std.time.timestamp();

    const writer = file.writer();
    try writer.print("{d} | {s}: {d} | New value: {d}\n", .{ timestamp, operation, amount, new_value });

    print("Operation logged to {s}\n", .{LOG_FILE});
}

fn showLog(allocator: std.mem.Allocator) !void {
    const file = std.fs.cwd().openFile(LOG_FILE, .{}) catch |err| switch (err) {
        error.FileNotFound => {
            print("No log file found\n", .{});
            return;
        },
        else => return err,
    };
    defer file.close();

    const file_size = try file.getEndPos();
    if (file_size == 0) {
        print("Log file is empty\n", .{});
        return;
    }

    const contents = try file.readToEndAlloc(allocator, file_size);
    defer allocator.free(contents);

    print("=== Counter Log ===\n", .{});
    print("{s}", .{contents});
    print("===================\n", .{});
}

fn printUsage(program_name: []const u8) void {
    print("Usage: {s} <operation> [amount]\n", .{program_name});
    print("Operations:\n", .{});
    print("  show         - Show current counter value\n", .{});
    print("  inc <amount> - Increment counter by amount\n", .{});
    print("  dec <amount> - Decrement counter by amount\n", .{});
    print("  log          - Show operation history\n", .{});
    print("\nExamples:\n", .{});
    print("  {s} inc 5    - Increment by 5\n", .{program_name});
    print("  {s} dec 3    - Decrement by 3\n", .{program_name});
    print("  {s} show     - Show current value\n", .{program_name});
    print("  {s} log      - Show operation history\n", .{program_name});
}

pub fn main() !void {
    var gpa = std.heap.DebugAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    if (args.len < 2) {
        printUsage(args[0]);
        return;
    }

    const operation = args[1];

    if (std.mem.eql(u8, operation, "show")) {
        const current_value = try readCounter(allocator);
        print("Current counter value: {}\n", .{current_value});
        return;
    }

    if (std.mem.eql(u8, operation, "log")) {
        try showLog(allocator);
        return;
    }

    if (args.len < 3) {
        print("Error: {s} operation requires an amount\n", .{operation});
        printUsage(args[0]);
        return;
    }

    const amount_str = args[2];
    const amount = std.fmt.parseInt(i64, amount_str, 10) catch |err| {
        print("Error: Invalid amount '{s}': {}\n", .{ amount_str, err });
        return;
    };

    const current_value = try readCounter(allocator);
    var new_value: i64 = undefined;
    var operation_name: []const u8 = undefined;

    if (std.mem.eql(u8, operation, "inc")) {
        new_value = current_value + amount;
        operation_name = "INC";
        print("Incrementing {} by {} = {}\n", .{ current_value, amount, new_value });
    } else if (std.mem.eql(u8, operation, "dec")) {
        new_value = current_value - amount;
        operation_name = "DEC";
        print("Decrementing {} by {} = {}\n", .{ current_value, amount, new_value });
    } else {
        print("Error: Unknown operation '{s}'\n", .{operation});
        printUsage(args[0]);
        return;
    }

    try writeCounter(new_value);

    logOperation(operation_name, amount, new_value) catch |err| {
        print("Warning: Failed to log operation: {}\n", .{err});
    };

    print("Operation completed successfully!\n", .{});
}
