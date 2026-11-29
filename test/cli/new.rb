# edgeway new: the files it creates (test scaffolding included) and the hint
# it prints, without invoking Spinel. CRuby only.
require "tmpdir"
require "stringio"
require_relative "../../lib/edgeway/cli"

Dir.mktmpdir do |dir|
  app = File.join(dir, "my_app")
  out = StringIO.new
  $stdout = out
  begin
    Edgeway::CLI::New.run([app])
  ensure
    $stdout = STDOUT
  end
  files = Dir.glob("**/*", File::FNM_DOTMATCH, base: app).select { |f| File.file?(File.join(app, f)) }.sort
  puts files
  puts "--"
  puts File.read(File.join(app, "test/test_helper.rb"))
  puts File.read(File.join(app, "test/controllers/health_test.rb")).lines.grep(/class|require/)
  puts File.read(File.join(app, "Gemfile")).lines.grep(/spinel_test-unit/).last
  %w[setup build deploy test].each { |b| puts "bin/#{b} executable: #{File.executable?(File.join(app, "bin/#{b}"))}" }
  # pnpm everywhere, npm/npx nowhere
  puts "package.json: #{File.read(File.join(app, "package.json"))[/"packageManager"/].inspect}"
  puts "mise.toml: #{File.read(File.join(app, "mise.toml")).lines.grep(/^(node|pnpm) =/).join.gsub("\n", "; ")}"
  puts File.read(File.join(app, "bin/deploy")).lines.grep_v(/\A#|\A\s*\z/)
  puts File.read(File.join(app, "bin/setup")).lines.grep(/edgeway|--local|database_id/)
  puts File.read(File.join(app, ".gitignore")).lines.grep(/wrangler/)
  puts YAML.safe_load_file(File.join(app, "config/edgeway.yml")).inspect
  npm = files.select { |f| File.read(File.join(app, f)).match?(/\bnpm\b|\bnpx\b/) }
  puts "mentions npm/npx: #{npm.inspect}"
  puts File.read(File.join(app, ".github/workflows/ci.yml")).lines.grep(/run:/)
  puts ".ruby-version: #{File.read(File.join(app, ".ruby-version")) == RUBY_VERSION + "\n"}"
  puts Edgeway::CLI::Build::PlatformConfig.load(app).name
  Dir.chdir(app) { Edgeway::CLI::Generate.run(["platform_config"]) }
  puts File.read(File.join(app, "wrangler.toml"))
  puts out.string.lines.last.sub(app, "APP")
end
