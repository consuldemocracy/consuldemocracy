# frozen_string_literal: true

module Sensemaker
  module Backend
    class << self
      def register(name, backend_class)
        backends[name.to_sym] = backend_class
      end

      def for(job, runtime_config:)
        name = ScriptRegistry.backend_for(job.script)
        backend_class = backends.fetch(name) do
          raise ArgumentError, "No Sensemaker backend registered for #{name.inspect}"
        end
        backend_class = backend_class.constantize if backend_class.is_a?(String)
        backend_class.new(job, runtime_config: runtime_config)
      end

      private

        def backends = (@backends ||= {})
    end

    register(:node, "Sensemaker::Backend::Node")
  end
end
