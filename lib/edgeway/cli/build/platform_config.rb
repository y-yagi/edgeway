# frozen_string_literal: true

require "date"
require_relative "platform_settings"

module Edgeway
  module CLI
    class Build
      class PlatformConfig
        # name => the platform class; each platform file registers itself.
        PLATFORMS = {}
        DEFAULT = "cloudflare"
        QUOTE_HINT = " (quote a date or time value to keep it a string)"
        # The keys every platform has; a platform adds its settings_key.
        KEYS = %w[platform name environments].freeze

        def self.load(root)
          path = File.join(root, "config", "edgeway.yml")
          return platform_named(DEFAULT, {}, present: false) unless File.exist?(path)

          settings = read_settings(path)
          raise Error, "config/edgeway.yml must be a Hash" unless settings.is_a?(Hash)

          platform = platform_named(settings.fetch("platform", DEFAULT), settings)
          check_keys(settings, platform)
          platform
        end

        # An unquoted 2026-10-01 is a Date in YAML; it is the string it reads as.
        def self.read_settings(path)
          stringify_dates(YAML.safe_load_file(path, permitted_classes: [Date]) || {})
        rescue Psych::Exception => e
          raise Error, "config/edgeway.yml: #{e.message}#{QUOTE_HINT if e.message.match?(/class: (Time|DateTime)\z/)}"
        end

        def self.stringify_dates(value)
          case value
          when Date then value.iso8601
          when Hash then value.to_h { |key, element| [key, stringify_dates(element)] }
          when Array then value.map { |element| stringify_dates(element) }
          else value
          end
        end

        def self.platform_named(name, settings = {}, present: true)
          platform = PLATFORMS[name]
          raise Error, "config/edgeway.yml: platform must be one of #{PLATFORMS.keys.join(", ")} (got #{name.inspect})" unless platform

          platform.new(PlatformSettings.new(settings, present:))
        end

        def self.check_keys(settings, platform)
          keys = KEYS + [platform.settings_key]
          unknown = settings.keys.map(&:to_s) - keys
          raise Error, "config/edgeway.yml: unknown #{unknown.join(", ")} (one of #{keys.join(", ")})" unless unknown.empty?

          check_settings_section(settings, platform.settings_key, "")
          check_environments(settings["environments"], keys - %w[platform environments], platform.settings_key)
        end

        def self.check_settings_section(section, key, prefix)
          return if section[key].nil? || section[key].is_a?(Hash)

          raise Error, "config/edgeway.yml: #{prefix}#{key} must be a Hash"
        end

        def self.check_environments(environments, keys, settings_key)
          return if environments.nil?
          raise Error, "config/edgeway.yml: environments must be a Hash of environments" unless environments.is_a?(Hash)

          environments.each do |env, section|
            next if section.nil?
            raise Error, "config/edgeway.yml: environments.#{env} must be a Hash" unless section.is_a?(Hash)

            unknown = section.keys.map(&:to_s) - keys
            raise Error, "config/edgeway.yml: unknown #{unknown.join(", ")} in environments.#{env} (one of #{keys.join(", ")})" unless unknown.empty?

            check_settings_section(section, settings_key, "environments.#{env}.")
          end
        end
      end
    end
  end
end

Dir[File.join(__dir__, "*_platform.rb")].sort.each { |file| require file }
