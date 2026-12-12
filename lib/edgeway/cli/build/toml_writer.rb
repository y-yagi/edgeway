# frozen_string_literal: true

module Edgeway
  module CLI
    class Build
      # Writes a Hash (as YAML loads it) as TOML. In a table the scalars and
      # arrays come first and the tables after them, each group in the order of
      # the Hash; an Array of Hashes is an array of tables.
      module TomlWriter
        BARE_KEY = /\A[A-Za-z0-9_-]+\z/
        ESCAPES = { "\\" => "\\\\", "\"" => "\\\"", "\b" => "\\b", "\t" => "\\t", "\n" => "\\n", "\f" => "\\f", "\r" => "\\r" }.freeze

        def self.generate(table)
          lines = []
          write_table(lines, [], table)
          lines.join("\n") + "\n"
        end

        def self.write_table(lines, path, table)
          values, tables = table.partition { |_key, value| !table?(value) && !table_array?(value) }
          values.each { |key, value| lines << "#{key_text(key)} = #{value_text(value, (path + [key]).join("."))}" }
          tables.each { |key, value| write_nested(lines, path + [key], value) }
        end

        def self.write_nested(lines, path, value)
          if table?(value)
            lines << "" unless lines.empty?
            lines << "[#{path_text(path)}]"
            write_table(lines, path, value)
          else
            value.each do |element|
              lines << "" unless lines.empty?
              lines << "[[#{path_text(path)}]]"
              write_table(lines, path, element)
            end
          end
        end

        def self.table?(value) = value.is_a?(Hash)

        def self.table_array?(value) = value.is_a?(Array) && !value.empty? && value.all?(Hash)

        def self.path_text(path) = path.map { |key| key_text(key) }.join(".")

        def self.key_text(key)
          key = key.to_s
          key.match?(BARE_KEY) ? key : string_text(key)
        end

        def self.value_text(value, where)
          case value
          when String then string_text(value)
          when Integer then integer_text(value, where)
          when true, false then value.to_s
          when Float then float_text(value)
          when Array then "[#{value.map { |element| value_text(element, where) }.join(", ")}]"
          when Hash then "{ #{value.map { |key, element| "#{key_text(key)} = #{value_text(element, where)}" }.join(", ")} }"
          else raise Error, "#{where}: #{value.inspect} cannot be written as TOML"
          end
        end

        def self.integer_text(value, where)
          raise Error, "#{where}: #{value} is beyond the 64 bits of a TOML integer" unless value.between?(-2**63, 2**63 - 1)

          value.to_s
        end

        def self.float_text(value)
          return (value.positive? ? "inf" : "-inf") if value.infinite?
          return "nan" if value.nan?

          value.to_s
        end

        def self.string_text(text)
          escaped = text.gsub(/[\\"\x00-\x1f\x7f]/) { |char| ESCAPES[char] || format("\\u%04X", char.ord) }
          "\"#{escaped}\""
        end
      end
    end
  end
end
