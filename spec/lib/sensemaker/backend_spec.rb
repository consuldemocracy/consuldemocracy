# frozen_string_literal: true

require "rails_helper"

describe Sensemaker::Backend do
  let(:job) { build(:sensemaker_job, script: "categorization_runner.ts") }
  let(:runtime_config) { instance_double(Sensemaker::RuntimeConfig) }

  describe ".for" do
    it "builds the backend registered for the job's script" do
      backend = Sensemaker::Backend.for(job, runtime_config: runtime_config)

      expect(backend).to be_a(Sensemaker::Backend::Node)
      expect(backend.job).to eq(job)
      expect(backend.runtime_config).to eq(runtime_config)
    end

    it "raises when no backend is registered for the job's script" do
      job.script = "unknown_runner.ts"

      expect { Sensemaker::Backend.for(job, runtime_config: runtime_config) }
        .to raise_error(ArgumentError, "No Sensemaker backend registered for nil")
    end
  end

  describe ".register" do
    let(:custom_backend) do
      Class.new do
        attr_reader :job, :runtime_config

        def initialize(job, runtime_config:)
          @job = job
          @runtime_config = runtime_config
        end
      end
    end

    after do
      backends = Sensemaker::Backend.singleton_class.instance_variable_get(:@backends)
      backends&.delete(:custom)
      Sensemaker::Backend.register(:node, Sensemaker::Backend::Node)
    end

    it "uses a registered backend for scripts that declare it" do
      allow(Sensemaker::ScriptRegistry).to receive(:backend_for).with(job.script).and_return(:custom)
      Sensemaker::Backend.register(:custom, custom_backend)

      backend = Sensemaker::Backend.for(job, runtime_config: runtime_config)

      expect(backend).to be_a(custom_backend)
      expect(backend.job).to eq(job)
      expect(backend.runtime_config).to eq(runtime_config)
    end

    it "replaces the backend previously registered under the same name" do
      Sensemaker::Backend.register(:node, custom_backend)

      backend = Sensemaker::Backend.for(job, runtime_config: runtime_config)

      expect(backend).to be_a(custom_backend)
    end
  end
end
