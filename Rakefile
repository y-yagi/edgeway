# frozen_string_literal: true

require "bundler/gem_tasks"
require "fileutils"
require "json"
require "open3"
require "spinel_test/unit/cli"
require "spinel_test/unit/toolchain"
require_relative "lib/edgeway/cli/toolchain"

# The tests are spinel_test-unit classes (xUnit style, named failures) in
# test/*_test.rb, each leg one run: `spinel_test-unit --ruby` under CRuby, one
# Spinel native build for the lot. Two directories keep the shape of Spinel's own
# tests instead: the script prints its results and the .expected file next to it
# is what it must print (stdout only):
#
#   test/cli/*.rb      the edgeway command, under CRuby
#   test/spinel/*.rb   Spinel only: they cannot run under CRuby (SQLiteAdapter's
#                      ffi_lib), so each is its own Spinel build
#
#   rake test                  both legs (the Spinel leg is skipped when
#                              there is no compiler), then test:cli and test:js
#   rake test:cruby            the unit tests under CRuby only
#   rake test:spinel           the unit tests and test/spinel/*.rb as Spinel builds
#   rake test:cli              the edgeway command: test/cli/*.rb (under CRuby;
#                              test_command.rb also runs edgeway test with Spinel)
#   rake test:js               test/js/*_test.mjs with plain node (skipped without node)
#   rake test:build            edgeway new, then edgeway build --release of that
#                              app with every Cloudflare service's C, to
#                              build/app.wasm; needs Spinel and the WASI SDK. Not
#                              part of rake test. --release because the default
#                              --incremental build can succeed on C that fails
#                              to compile as one unit
#   rake test:update           rewrite test/cli/*.expected from CRuby's output
#   rake bench                 build benchmark/request.rb with Spinel (native, no
#                              --incremental) into tmp/bench/request and run it;
#                              ITERATIONS=N sets the requests per round, best of 5
#   rake bench:ruby            the same script under CRuby
#   rake bench:widen           count the slots Spinel widened to untyped (boxed
#                              poly slow path) in benchmark/request.rb, by file
#   SPINEL=/path/to/spinel     the compiler (default: spinel on PATH, then
#                              `mise which spinel`; see Edgeway::CLI::Toolchain)
#   JOBS=N                     how many test/spinel/*.rb tests build at once
#                              (default: the CPU count, honouring cgroup limits;
#                              each cc peaks around 350MB); when set, also how many
#                              units the one spinel_test-unit build is compiled
#                              as (otherwise its own default)
UNIT_TESTS = Dir["test/*_test.rb"].sort
CLI_TESTS = Dir["test/cli/*.rb"].sort
# Spinel only (ffi_lib / ffi_source can't be read by CRuby, like d1.rb).
SPINEL_ONLY_TESTS = Dir["test/spinel/*.rb"].sort

# Returns [passed, text] without printing, so it can run on a worker thread.
def check_test(name, cmd, expected)
  out, _err, status = Open3.capture3(*cmd, stdin_data: "")
  if status.success? && out == File.read(expected)
    [true, "ok   #{name}\n"]
  else
    actual = "tmp/#{File.basename(name)}.actual"
    File.write(actual, out)
    diff, _s = Open3.capture2("diff", expected, actual)
    [false, "FAIL #{name}\n#{diff.lines.first(20).join}"]
  end
end

def run_test(name, cmd, expected)
  passed, text = check_test(name, cmd, expected)
  puts text
  passed
end

def check_spinel_test(spinel, test)
  bin = "tmp/spinel/#{File.basename(test, ".rb")}"
  compile_and_check(spinel, test, bin)
rescue SystemCallError => e
  [false, "FAIL spinel #{test} (#{e.class}: #{e.message})\n"]
end

def compile_and_check(spinel, test, bin)
  _o, err, status = Open3.capture3(spinel, "-I", "lib", test, "-o", bin)
  if status.success?
    check_test("spinel #{test}", [bin], test.sub(/\.rb\z/, ".expected"))
  else
    [false, "FAIL spinel #{test} (compile)\n#{err.lines.first(8).join}"]
  end
end

def run_unit_tests(*options)
  SpinelTest::Unit::CLI.start([*options, "-I", "lib", *UNIT_TESTS]).zero?
end

def with_env(variables)
  previous = variables.to_h { |name, _value| [name, ENV[name]] }
  variables.each { |name, value| ENV[name] = value }
  yield
ensure
  previous.each { |name, value| ENV[name] = value }
end

def spinel_jobs
  jobs = ENV.fetch("JOBS", SpinelTest::Unit::Toolchain.cpus).to_i
  jobs.positive? ? jobs : 1
end

def unit_test_jobs
  ENV["JOBS"] ? spinel_jobs.to_s : ENV["SPINEL_TEST_UNIT_JOBS"]
end

def check_spinel_tests(spinel, tests)
  queue = Queue.new
  tests.each_index { |index| queue << index }
  queue.close
  results = Array.new(tests.size)
  workers = Array.new([spinel_jobs, tests.size].min) do
    Thread.new do
      while (index = queue.pop)
        results[index] = check_spinel_test(spinel, tests[index])
      end
    end
  end
  workers.each(&:join)
  results
end

BUILD_APP = "tmp/build_app"
BUILD_APP_CACHE_CONFIG = <<~YAML
  development:
    store: kv
    binding: CACHE
YAML

def build_test_spinel
  Edgeway::CLI::Toolchain.spinel || abort("rake test:build needs a Spinel compiler (set SPINEL=...)")
end

def require_wasi_sdk
  Edgeway::CLI::Toolchain.wasi_sdk || abort("rake test:build needs the WASI SDK (set WASI_SDK=...)")
end

def run_edgeway(*arguments, env: {}, directory: ".")
  sh env, RbConfig.ruby, "-I", File.expand_path("lib"), File.expand_path("exe/edgeway"), *arguments, chdir: directory
end

def create_build_app
  FileUtils.rm_rf(BUILD_APP)
  FileUtils.mkdir_p("tmp")
  run_edgeway("new", BUILD_APP)
  # The app's mise.toml is untrusted, so mise shims (ruby, spinel) would refuse
  # to run there; without it they use the repository's mise.toml above it.
  FileUtils.rm(File.join(BUILD_APP, "mise.toml"))
  File.write(File.join(BUILD_APP, "config/cache.yml"), BUILD_APP_CACHE_CONFIG)
end

def check_built_wasm
  wasm = File.join(BUILD_APP, "build/app.wasm")
  abort "#{wasm} was not built" unless File.file?(wasm)

  puts "ok   build --release (#{File.size(wasm)} bytes of wasm)"
end

namespace :test do
  desc "Build a new app with edgeway build --release (needs Spinel and the WASI SDK)"
  task :build do
    spinel = build_test_spinel
    require_wasi_sdk
    create_build_app
    run_edgeway("build", "--release", env: { "SPINEL" => spinel }, directory: BUILD_APP)
    check_built_wasm
  end

  desc "Run test/*_test.rb under CRuby"
  task :cruby do
    abort "CRuby leg failed" unless run_unit_tests("--ruby")
  end

  desc "Run test/spinel/*.rb and test/*_test.rb as Spinel native builds"
  task :spinel do
    spinel = Edgeway::CLI::Toolchain.spinel
    unless spinel
      puts "skip spinel leg: no Spinel compiler (set SPINEL=...)"
      next
    end
    FileUtils.mkdir_p("tmp/spinel")
    results = check_spinel_tests(spinel, SPINEL_ONLY_TESTS)
    results.each { |_passed, text| puts text }
    unit_passed = with_env("SPINEL" => spinel, "SPINEL_TEST_UNIT_JOBS" => unit_test_jobs) { run_unit_tests }
    abort "Spinel leg failed" unless [*results.map(&:first), unit_passed].all?
  end

  desc "Rewrite test/cli/*.expected from CRuby's output"
  task :update do
    CLI_TESTS.each do |t|
      out, _err, status = Open3.capture3("ruby", "-I", "lib", t, stdin_data: "")
      abort "#{t} failed" unless status.success?
      File.write(t.sub(/\.rb\z/, ".expected"), out)
    end
  end
end

BENCHMARK = "benchmark/request.rb"
BENCHMARK_BIN = "tmp/bench/request"
BENCHMARK_TYPES = "tmp/bench/request.types.json"
BUILTINS_BUCKET = "(spinel builtins)"

def benchmark_arguments
  ENV["ITERATIONS"] ? [ENV["ITERATIONS"]] : []
end

def benchmark_spinel
  Edgeway::CLI::Toolchain.spinel || abort("rake bench needs a Spinel compiler (set SPINEL=...)")
end

def build_benchmark(*arguments)
  FileUtils.mkdir_p("tmp/bench")
  sh benchmark_spinel, "-I", "lib", BENCHMARK, *arguments
end

def widened_warnings(types_path)
  diagnostics = JSON.parse(File.read(types_path)).fetch("diagnostics", [])
  diagnostics.select do |item|
    item["severity"] == "warning" && %w[param return].include?(item["slot"])
  end
end

def unreachable_warning?(warning)
  warning.fetch("why", []).any? { |step| step["note"] == "never bound: no call site gives it a type" }
end

def repo_relative_file(file)
  path = File.expand_path(file.to_s)
  root = "#{Dir.pwd}/"
  path.start_with?(root) ? path.delete_prefix(root) : BUILTINS_BUCKET
end

def lib_warning?(warning)
  repo_relative_file(warning["file"]).start_with?("lib/")
end

def print_slot_counts(warnings)
  warnings.group_by { |item| item["slot"] }.sort.each { |slot, items| puts "  #{slot}: #{items.size}" }
end

def print_file_counts(warnings)
  counts = warnings.group_by { |item| repo_relative_file(item["file"]) }
  counts.sort_by { |file, items| [-items.size, file] }.each do |file, items|
    puts format("  %5d  %s", items.size, file)
  end
end

def print_widened_report(warnings)
  unreachable, reached = warnings.partition { |item| unreachable_warning?(item) }
  puts "widened slots (reached by the benchmark): #{reached.size}, in lib/: #{reached.count { |item| lib_warning?(item) }}"
  print_slot_counts(reached)
  puts "by file:"
  print_file_counts(reached)
  puts "never bound (no call site from the benchmark): #{unreachable.size}"
  print_file_counts(unreachable)
end

namespace :bench do
  desc "Run benchmark/request.rb under CRuby (ITERATIONS=N)"
  task :ruby do
    sh "ruby", "-I", "lib", BENCHMARK, *benchmark_arguments
  end

  desc "Count the slots Spinel widened to untyped in benchmark/request.rb"
  task :widen do
    build_benchmark("--emit-types", "-o", BENCHMARK_TYPES)
    print_widened_report(widened_warnings(BENCHMARK_TYPES))
  end
end

desc "Build benchmark/request.rb with Spinel and run it (ITERATIONS=N)"
task :bench do
  build_benchmark("-o", BENCHMARK_BIN)
  sh BENCHMARK_BIN, *benchmark_arguments
end

desc "Test the edgeway command: build's main.rb, new, routes, test (under CRuby)"
task "test:cli" do
  FileUtils.mkdir_p("tmp")
  results = CLI_TESTS.map { |t| run_test("cruby #{t}", ["ruby", "-I", "lib", t], t.sub(/\.rb\z/, ".expected")) }
  abort "CLI tests failed" unless results.all?

  require "tmpdir"
  Dir.mktmpdir do |dir|
    exe = File.expand_path("exe/edgeway")
    lib = File.expand_path("lib")
    sh "ruby", "-I", lib, exe, "new", File.join(dir, "demo")
    %w[setup build deploy].each do |bin|
      abort "bin/#{bin} is not executable" unless File.executable?(File.join(dir, "demo/bin/#{bin}"))
    end
    out, _err, _status = Open3.capture3("ruby", "-I", lib, exe, "routes", chdir: File.join(dir, "demo"))
    abort "routes printed #{out.inspect}" unless out.include?("health#show")
    puts "ok   cli new, routes"
  end
end

desc "Test test/js/*_test.mjs with plain node (skipped when node is missing)"
task "test:js" do
  node = Edgeway::CLI::Toolchain.find_on_path("node")
  if node
    Dir["test/js/*_test.mjs"].sort.each { |t| sh node, t }
  else
    puts "skip test:js: no node"
  end
end

desc "Run the tests under CRuby and Spinel, then test:cli and test:js"
task test: ["test:cruby", "test:spinel", "test:cli", "test:js"]

task default: :test
