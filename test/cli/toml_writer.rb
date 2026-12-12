require_relative "../../lib/edgeway/cli"

Writer = Edgeway::CLI::Build::TomlWriter

puts Writer.generate(
  "name" => "app", "count" => 3, "ratio" => 0.5, "big" => 1.0e20, "on" => true, "off" => false,
  "list" => [1, 2], "words" => %w[a b], "nested_list" => [[1, 2], ["x"]], "empty" => []
)

puts "--"
puts Writer.generate("text" => "a \"quoted\" back\\slash\ttab\nnewline \u0001 é 日本")
puts Writer.generate("odd key" => 1, "dotted.key" => 2, "bare-key_1" => 3, "" => 4)

puts "--"
puts Writer.generate(
  "late" => { "enabled" => true, "deep" => { "level" => 2, "flag" => false }, "after" => "x" },
  "first" => "scalar before the table"
)

puts "--"
puts Writer.generate(
  "ratelimits" => [
    { "name" => "A", "simple" => { "limit" => 100, "period" => 60 }, "tag" => "x" },
    { "name" => "B", "simple" => { "limit" => 5, "period" => 10 } }
  ],
  "vars" => { "KEY" => "value" }
)

puts "--"
puts Writer.generate("mixed" => [{ "a" => 1 }, 2], "inline" => [[{ "b" => "c" }]], "empty_table" => {})
puts Writer.generate("env" => { "a.b" => { "c" => 1 } })

puts "--"
[{ "key" => nil }, { "list" => [1, nil] }, { "table" => { "key" => nil } }, { "symbol" => :value }].each do |table|
  Writer.generate(table)
rescue Edgeway::CLI::Error => e
  puts e.message
end
puts Writer.generate("float" => Float::INFINITY) + Writer.generate("float" => -Float::INFINITY) + Writer.generate("float" => Float::NAN)
