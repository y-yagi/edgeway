# frozen_string_literal: true

module Edgeway
  module CLI
    class Build
      # What config/edgeway.yml says, for one environment: the top level with
      # that environment's section of environments: merged over it.
      class PlatformSettings
        # present: whether there is a config/edgeway.yml.
        def initialize(settings = {}, present: true)
          @settings = settings
          @present = present
        end

        def present? = @present

        # The environment's own name, else the top level's; the block, when
        # given, makes the name of an environment that has none of its own from the top level's.
        def name(env)
          own = (@settings["environments"] || {}).dig(env, "name")
          return own unless own.nil?

          block_given? ? yield(@settings["name"]) : @settings["name"]
        end

        def section(key, env) = for_env(env)[key]

        private

        def for_env(env)
          environments = @settings["environments"] || {}
          deep_merge(@settings.reject { |key, _value| key == "environments" }, environments[env] || {})
        end

        def deep_merge(base, overrides)
          base.merge(overrides) do |_key, base_value, override_value|
            next base_value if base_value.is_a?(Hash) && override_value.nil?

            base_value.is_a?(Hash) && override_value.is_a?(Hash) ? deep_merge(base_value, override_value) : override_value
          end
        end
      end
    end
  end
end
