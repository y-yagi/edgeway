# frozen_string_literal: true

require_relative "database_config"

module Edgeway
  module CLI
    class Build
      class AppConfig
        # adapter: => the file build/main.rb requires for it.
        ADAPTERS = {
          "d1" => "edgeway/service/cloudflare/d1",
          "memory" => "edgeway/db/memory"
        }.freeze

        attr_reader :env, :adapter, :binding_name, :databases, :sessions, :database_entries

        def self.load(root, env)
          config = DatabaseConfig.new(root, extra_keys: PlatformConfig.load(root).database_keys)
          section = config.section(env)
          config.check_keys(section, env)
          databases = config.databases_in(section, env)
          sessions = config.session_bindings(section, env)
          new(env, section["adapter"].to_s, config.primary_binding(section), databases, sessions, config.entries_in(section, env))
        end

        # database_entries: the database.yml entry of each database by name ("primary" is the environment's section itself).
        def initialize(env, adapter, binding_name, databases = {}, sessions = [], database_entries = {})
          raise Error, "unknown database adapter #{adapter.inspect} (one of #{ADAPTERS.keys.join(", ")})" unless ADAPTERS.key?(adapter)

          @env = env
          @adapter = adapter
          @binding_name = binding_name
          @databases = databases
          @sessions = adapter == "d1" ? sessions : []
          @database_entries = database_entries
        end

        def adapter_file = ADAPTERS.fetch(@adapter)

        # Every database by name, "primary" first, to its binding.
        def database_bindings = { "primary" => @binding_name }.merge(@databases)

        # The bindings of the databases that keep data (not the memory adapter's), each once.
        def stored_bindings = @adapter == "memory" ? [] : database_bindings.values.uniq

        # Where the migrations of each database are, from the app's root.
        def migration_directories
          database_bindings.to_h { |name, _binding| [name, name == "primary" ? "db/migrations" : "db/#{name}/migrations"] }
        end
      end
    end
  end
end
