# frozen_string_literal: true

require "optparse"

module Edgeway
  module CLI
    # edgeway databases: the bindings of the databases that keep data, one per
    # line, for the scripts that migrate them all (bin/setup, bin/deploy).
    # --migrated leaves out (and says so on stderr) those whose migrations
    # directory does not exist: there is nothing to apply to them.
    class Databases
      def self.run(args)
        env = "development"
        migrated = false
        OptionParser.new do |parser|
          parser.banner = "Usage: edgeway databases [--env ENV] [--migrated]"
          parser.on("--env ENV", "environment (default: development)") { |name| env = name }
          parser.on("--migrated", "only the databases that have a migrations directory") { migrated = true }
        end.parse!(args)
        raise Error, "edgeway databases takes no arguments (got #{args.join(" ")})" unless args.empty?

        new(Dir.pwd, Build::AppConfig.load(Dir.pwd, env)).print_bindings(migrated:)
      end

      def initialize(root, config)
        @root = root
        @config = config
      end

      def print_bindings(migrated:)
        puts migrated ? migrated_bindings : @config.stored_bindings
      end

      private

      def migrated_bindings
        directories = @config.migration_directories
        @config.database_bindings.filter_map do |name, binding_name|
          next unless @config.stored_bindings.include?(binding_name)
          next binding_name if File.directory?(File.join(@root, directories.fetch(name)))

          warn "edgeway: skipping #{binding_name}: no #{directories.fetch(name)} directory"
        end.uniq
      end
    end
  end
end
