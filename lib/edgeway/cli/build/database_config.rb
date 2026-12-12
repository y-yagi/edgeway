# frozen_string_literal: true

module Edgeway
  module CLI
    class Build
      class DatabaseConfig
        DATABASE_NAME = /\A[a-z_][a-z0-9_]*\z/
        SECTION_KEYS = %w[adapter binding sessions databases].freeze
        ENTRY_KEYS = %w[binding sessions].freeze

        # extra_keys: what the platform accepts besides these in a database's entry.
        def initialize(root, extra_keys: [])
          @root = root
          @extra_keys = extra_keys
        end

        def check_keys(section, env)
          check_known(section, SECTION_KEYS + @extra_keys, "the #{env} section")
          databases_in(section, env).each_key do |name|
            check_known(section["databases"].fetch(name), ENTRY_KEYS + @extra_keys, "databases.#{name} in #{env}")
          end
        end

        def section(env)
          section = sections[env]
          raise Error, "config/database.yml has no #{env} section" unless section.is_a?(Hash)

          section
        end

        def section?(env)
          File.exist?(path) && sections[env].is_a?(Hash)
        end

        def databases_in(section, env)
          entries = section["databases"] || {}
          raise Error, "config/database.yml: databases in #{env} must be a Hash" unless entries.is_a?(Hash)

          entries.to_h { |name, entry| [name, database_binding(name, entry, env)] }
        end

        def entries_in(section, env)
          others = databases_in(section, env).keys.to_h { |name| [name, section["databases"].fetch(name)] }
          { "primary" => section }.merge(others)
        end

        def primary_binding(section) = (section["binding"] || "DB").to_s

        def session_bindings(section, env)
          bindings = []
          bindings << primary_binding(section) if sessions?(section, "the #{env} section")
          (section["databases"] || {}).each do |name, entry|
            bindings << entry["binding"].to_s if sessions?(entry, "databases.#{name} in #{env}")
          end
          bindings.uniq
        end

        def names
          names = []
          return names unless File.exist?(path)

          sections.each do |env, section|
            next unless section.is_a?(Hash)
            databases_in(section, env).each_key { |name| names << name unless names.include?(name) }
          end
          names
        end

        private

        def path = File.join(@root, "config", "database.yml")

        def sections
          raise Error, "no config/database.yml in #{@root} (is this an Edgeway app?)" unless File.exist?(path)

          YAML.safe_load_file(path) || {}
        end

        def check_known(entry, keys, where)
          unknown = entry.keys.map(&:to_s) - keys
          raise Error, "config/database.yml: unknown #{unknown.join(", ")} in #{where} (one of #{keys.join(", ")})" unless unknown.empty?
        end

        def sessions?(entry, where)
          return false unless entry.is_a?(Hash) && entry.key?("sessions")
          return entry["sessions"] if [true, false].include?(entry["sessions"])

          raise Error, "config/database.yml: sessions in #{where} must be true or false"
        end

        def database_binding(name, entry, env)
          unless name.is_a?(String) && name.match?(DATABASE_NAME) && name != "primary"
            raise Error, "config/database.yml: bad database name #{name.inspect} in #{env} (lowercase letters, digits and _, and not primary)"
          end

          binding_name = entry.is_a?(Hash) ? entry["binding"].to_s : ""
          raise Error, "config/database.yml: databases.#{name} in #{env} has no binding:" if binding_name.empty?

          binding_name
        end
      end
    end
  end
end
