require "tmpdir"
require "fileutils"
require "stringio"
require_relative "../../lib/edgeway/cli"

def write(root, path, text = "")
  full = File.join(root, path)
  FileUtils.mkdir_p(File.dirname(full))
  File.write(full, text)
end

def app(files)
  Dir.mktmpdir do |root|
    write(root, "config/routes.rb")
    files.each { |path, text| write(root, path, text) }
    yield root
  end
end

def generated(root, env = "development")
  Edgeway::CLI::Build.new(root, env).write_platform_config
  File.read(File.join(root, "wrangler.toml"))
end

def error_of
  yield
  "no error"
rescue Edgeway::CLI::Error => e
  e.message
end

DATABASE_YML = <<~YML
  development:
    adapter: d1
    binding: DB
  production:
    adapter: d1
    binding: DB
    database_id: 5a0e0d3c-1111-2222-3333-444455556666
    databases:
      analytics:
        binding: ANALYTICS
      audit_log:
        binding: AUDIT
        database_name: audit
        database_id: 9b9b9b9b-1111-2222-3333-444455556666
  test:
    adapter: memory
YML

CACHE_YML = <<~YML
  development:
    store: kv
    binding: CACHE
  production:
    store: kv
    binding: CACHE
    id: 0123456789abcdef0123456789abcdef
YML

EDGEWAY_YML = <<~YML
  platform: cloudflare
  name: shop
  cloudflare:
    compatibility_date: "2026-10-01"
    observability:
      enabled: true
    vars:
      CORS_ORIGINS: "http://localhost:3000"
      GREETING: "say \\"hi\\""
    ratelimits:
      - name: API_LIMITER
        namespace_id: "1001"
        simple:
          limit: 100
          period: 60
    routes: [one.example, two.example]
  environments:
    production:
      cloudflare:
        vars:
          CORS_ORIGINS: "https://app.example"
        routes: [prod.example]
YML

FILES = { "config/edgeway.yml" => EDGEWAY_YML, "config/database.yml" => DATABASE_YML, "config/cache.yml" => CACHE_YML }.freeze

app(FILES) do |root|
  %w[development production test].each do |env|
    puts "== #{env}"
    puts generated(root, env)
  rescue Edgeway::CLI::Error => e
    puts e.message
  end
end

puts "--"
app("config/database.yml" => "development:\n  adapter: memory\n", "config/edgeway.yml" => "name: plain\n") do |root|
  puts generated(root)
end

puts "--"
app("config/database.yml" => "development:\n  adapter: d1\n", "config/edgeway.yml" => "name: plain\nenvironments:\n  development:\n    name: renamed\n") do |root|
  puts generated(root)
end

puts "--"
Edgeway::CLI::Build::CloudflareWranglerConfig::GENERATED_KEYS.each_key do |key|
  yml = "name: shop\ncloudflare:\n  #{key}: x\n"
  app("config/edgeway.yml" => yml, "config/database.yml" => "development:\n  adapter: d1\n") do |root|
    puts error_of { generated(root) }
  end
end
app("config/edgeway.yml" => "name: shop\nenvironments:\n  production:\n    cloudflare:\n      main: x\n", "config/database.yml" => DATABASE_YML) do |root|
  puts error_of { generated(root) }
  puts error_of { generated(root, "production") }
end

puts "--"
database = "development:\n  adapter: d1\n"
[
  ["config/edgeway.yml", "cloudflare: {}\n"],
  ["config/edgeway.yml", "name: 5\n"],
  ["config/edgeway.yml", "name: shop\ncloudflare: nope\n"],
  ["config/database.yml", "development:\n  adapter: d1\n  database_name: 5\n"],
  ["config/database.yml", "development:\n  adapter: d1\n  database_id: ''\n"],
  ["config/database.yml", "development:\n  adapter: d1\n  databases:\n    analytics:\n      binding: A\n      database_id: [1]\n"]
].each do |path, text|
  files = { "config/edgeway.yml" => "name: shop\n", "config/database.yml" => database }.merge(path => text)
  app(files) { |root| puts error_of { generated(root) } }
end
app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => database, "config/cache.yml" => "development:\n  store: kv\n  binding: C\n  id: ''\n") do |root|
  puts error_of { generated(root) }
end

puts "--"
app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => database) do |root|
  puts generated(root).lines.first
  write(root, "wrangler.toml", "name = \"shop\"\n")
  puts error_of { generated(root) }.gsub(root, "ROOT")
  puts File.read(File.join(root, "wrangler.toml"))
  File.delete(File.join(root, "wrangler.toml"))
  generated(root)
  puts error_of { generated(root) }
end

puts "--"
def generate_platform_config(root, *args)
  out = StringIO.new
  $stdout = out
  Dir.chdir(root) { Edgeway::CLI::Generate.run(["platform_config", *args]) }
  out.string
ensure
  $stdout = STDOUT
end

app(FILES) do |root|
  puts generate_platform_config(root)
  puts File.read(File.join(root, "wrangler.toml")).lines.grep(/CORS|routes/)
  puts generate_platform_config(root, "--env", "production")
  puts File.read(File.join(root, "wrangler.toml")).lines.grep(/CORS|routes/)
  puts File.exist?(File.join(root, "build"))
  puts error_of { generate_platform_config(root, "--env", "staging") }
end
Dir.mktmpdir do |root|
  message = error_of { generate_platform_config(root) }
  puts message.gsub(File.realpath(root), "ROOT").gsub(root, "ROOT")
end
puts error_of { Edgeway::CLI::Generate.run(["model"]) }.lines.first

puts "--"
def databases_of(root, *args)
  out = StringIO.new
  $stdout = out
  Dir.chdir(root) { Edgeway::CLI::Databases.run(args) }
  out.string.lines.map(&:strip).inspect
ensure
  $stdout = STDOUT
end

app(FILES) do |root|
  puts databases_of(root)
  puts databases_of(root, "--env", "production")
  puts databases_of(root, "--env", "test")
end

puts "--"
YAML_WITH_SCALARS = <<~YML
  name: shop
  cloudflare:
    compatibility_date: 2026-10-01
    vars:
      PAGE_SIZE: 20
      DEBUG: true
      RATIO: 1.5
      LIST: [1, 2]
    assets:
      not_found_handling: single-page-application
      run_worker_first: ["/health", "/todos/*"]
  environments:
    production:
      cloudflare:
        vars:
          PAGE_SIZE: 50
YML
app("config/edgeway.yml" => YAML_WITH_SCALARS, "config/database.yml" => "development:\n  adapter: memory\nproduction:\n  adapter: memory\n") do |root|
  puts generated(root)
  puts generated(root, "production").lines.grep(/PAGE_SIZE/)
end

puts "--"
[
  "cloudflare:\n  assets:\n    directory: ./other\n",
  "cloudflare:\n  assets: nope\n",
  "cloudflare:\n  env: {}\n",
  "cloudflare:\n  vars: nope\n",
  "cloudflare:\n  empty: [1, ~]\n",
  "environments:\n  production:\n    cloudflare: nope\n",
  "cloudflare: nope\n",
  "cloudflare: [\n",
  "cloudflare: &anchor {}\nother: *anchor\n",
  "cloudflare:\n  at: !ruby/object:Object {}\n"
].each do |yml|
  app("config/edgeway.yml" => "name: shop\n#{yml}", "config/database.yml" => "development:\n  adapter: memory\nproduction:\n  adapter: memory\n") do |root|
    puts error_of { generated(root) }.lines.first.gsub(/\(\S+\):/, "(FILE):")
    puts error_of { generated(root, "production") }.lines.first.gsub(/\(\S+\):/, "(FILE):")
  end
end

puts "--"
shared = "development:\n  adapter: d1\n  binding: DB\n  databases:\n    analytics:\n      binding: DB\n"
app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => shared) do |root|
  puts error_of { generated(root) }
end
shared_pair = "development:\n  adapter: d1\n  binding: A\n  databases:\n    one:\n      binding: B\n    two:\n      binding: B\n"
app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => shared_pair) do |root|
  puts error_of { generated(root) }
  config = Edgeway::CLI::Build::AppConfig.load(root, "development")
  puts config.stored_bindings.inspect
end

puts "--"
ids = Edgeway::CLI::Build::CloudflareWranglerConfig
puts ids.placeholder_database_id("primary"), ids.placeholder_database_id("analytics"), ids.placeholder_database_id("primary") == ids.placeholder_database_id("primary")
puts ids.placeholder_database_id("primary").match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
reordered = "development:\n  adapter: d1\n  binding: DB\n  databases:\n    b:\n      binding: B\n    a:\n      binding: A\n"
original = "development:\n  adapter: d1\n  binding: DB\n  databases:\n    a:\n      binding: A\n    b:\n      binding: B\n"
[original, reordered].map do |database_yml|
  app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => database_yml) do |root|
    generated(root).scan(/binding = "(\w+)"\ndatabase_name = "[\w-]+"\ndatabase_id = "([\w-]+)"/).sort.to_h
  end
end.each_cons(2) { |before, after| puts before == after }

puts "--"
%w[wrangler.json wrangler.jsonc].each do |file|
  app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => "development:\n  adapter: memory\n") do |root|
    write(root, file, "{}")
    puts error_of { generated(root) }.gsub(root, "ROOT").lines.first[0, 60]
    puts File.exist?(File.join(root, "wrangler.toml"))
  end
end

puts "--"
def migrated_databases_of(root, env)
  out = StringIO.new
  err = StringIO.new
  $stdout = out
  $stderr = err
  Dir.chdir(root) { Edgeway::CLI::Databases.run(["--env", env, "--migrated"]) }
  [out.string.lines.map(&:strip), err.string]
ensure
  $stdout = STDOUT
  $stderr = STDERR
end

app(FILES) do |root|
  FileUtils.mkdir_p(File.join(root, "db/migrations"))
  FileUtils.mkdir_p(File.join(root, "db/audit_log/migrations"))
  puts migrated_databases_of(root, "production").inspect
  puts migrated_databases_of(root, "development").inspect
end

puts "--"
ENVIRONMENT_NAMES = <<~YML
  name: app
  environments:
    staging:
      cloudflare:
        vars:
          A: b
    qa:
      name: app-quality
YML
DATABASES = "development:\n  adapter: d1\nstaging:\n  adapter: d1\n  databases:\n    reports:\n      binding: R\nqa:\n  adapter: d1\nproduction:\n  adapter: d1\n"
app("config/edgeway.yml" => ENVIRONMENT_NAMES, "config/database.yml" => DATABASES) do |root|
  %w[development staging qa production].each do |env|
    puts "#{env}: " + generated(root, env).lines.grep(/\Aname|database_name/).map(&:strip).join(", ")
  end
end

puts "--"
app("config/database.yml" => "development:\n  adapter: memory\n") do |root|
  puts error_of { generated(root) }
end
app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => "development:\n  adapter: d1\n  database_nam: x\n") do |root|
  puts error_of { generated(root) }
end

puts "--"
[
  "cloudflare:\n  vars:\n    A: null\n",
  "cloudflare:\n  routes: [null]\n",
  "environments:\n  production:\n    cloudflare:\n      vars:\n        A: ~\n"
].each do |yml|
  app("config/edgeway.yml" => "name: shop\n#{yml}", "config/database.yml" => "development:\n  adapter: memory\nproduction:\n  adapter: memory\n") do |root|
    puts error_of { generated(root) }
    puts error_of { generated(root, "production") }
  end
end

puts "--"
BASE_EDGEWAY = <<~YML
  name: shop
  cloudflare:
    vars:
      A: a
    routes: [one]
YML
[
  "environments:\n  production:\n",
  "environments:\n  production:\n    cloudflare:\n",
  "environments:\n  production:\n    cloudflare:\n      vars:\n",
  "environments:\n  production:\n    cloudflare:\n      vars:\n        B: b\n"
].each do |overrides|
  app("config/edgeway.yml" => BASE_EDGEWAY + overrides, "config/database.yml" => "development:\n  adapter: memory\nproduction:\n  adapter: memory\n") do |root|
    puts generated(root, "production").lines.grep(/\A(A|B|routes) /).map(&:strip).join(", ")
  end
end
app("config/edgeway.yml" => "name: shop\ncloudflare:\n  vars:\n  assets:\n", "config/database.yml" => "development:\n  adapter: memory\n") do |root|
  puts generated(root).lines.grep(/vars|assets/).map(&:strip).inspect
end

puts "--"
[
  "environments:\n  qa:\n    name: 5\n",
  "environments:\n  qa:\n    name: ''\n"
].each do |yml|
  app("config/edgeway.yml" => "name: shop\n#{yml}", "config/database.yml" => "qa:\n  adapter: memory\n") do |root|
    puts error_of { generated(root, "qa") }
  end
end
app("config/edgeway.yml" => "name: shop\ncloudflare:\n  at: 2026-10-01 10:00:00\n", "config/database.yml" => "development:\n  adapter: memory\n") do |root|
  puts error_of { generated(root) }
end
app("config/edgeway.yml" => "name: shop\ncloudflare:\n  big: 9223372036854775808\n", "config/database.yml" => "development:\n  adapter: memory\n") do |root|
  puts error_of { generated(root) }
end
app("config/edgeway.yml" => "name: shop\ncloudflare:\n  big: 9223372036854775807\n", "config/database.yml" => "development:\n  adapter: memory\n") do |root|
  puts generated(root).lines.grep(/big/)
end

puts "--"
[
  "development:\n  adapter: d1\n  binding: DB\n  databases:\n    analytics:\n      binding: ANALYTICS\n      database_name: DB\n",
  "development:\n  adapter: d1\n  binding: DB\n  databases:\n    analytics:\n      binding: ANALYTICS\n      database_name: same\n    other:\n      binding: OTHER\n      database_name: same\n",
  "development:\n  adapter: d1\n  binding: DB\n  database_name: DB\n",
  "development:\n  adapter: d1\n  databases:\n    on:\n      binding: X\n",
  "development:\n  adapter: d1\n  databases:\n    true:\n      binding: X\n"
].each do |database_yml|
  app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => database_yml) do |root|
    puts error_of { generated(root) }
  end
end

puts "--"
app(FILES) do |root|
  puts error_of { generate_platform_config(root, "extra") }
  puts error_of { databases_of(root, "extra") }
end

puts "--"
same_id = "development:\n  adapter: d1\n  binding: DB\n  database_id: abc\n  databases:\n    analytics:\n      binding: ANALYTICS\n      database_id: abc\n"
app("config/edgeway.yml" => "name: shop\n", "config/database.yml" => same_id) do |root|
  puts error_of { generated(root) }
end
app("config/edgeway.yml" => "name: shop\nenvironments:\n  qa:\n    name: 5\n", "config/database.yml" => "qa:\n  adapter: memory\n") do |root|
  puts error_of { generated(root, "qa") }
end
