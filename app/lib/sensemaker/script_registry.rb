# frozen_string_literal: true

module Sensemaker
  module ScriptRegistry
    REPORT_UI = "sensemaking-report-ui"
    HEALTH_CHECK = "health_check_runner.ts"
    CATEGORIZE = "categorization_runner.ts"
    ADVANCED = "advanced_runner.ts"
    SUMMARY = "runner.ts"

    class << self
      def register(id, backend:, logical_name:, i18n_key:, artefact_config:,
                   publishable: false, internal: false, requires_input: true,
                   prep_steps: [], output_flag: :output_file, **extra)
        registry[id.to_s] = {
          backend: backend.to_sym,
          logical_name: logical_name.to_sym,
          publishable: publishable,
          internal: internal,
          requires_input: requires_input,
          prep_steps: prep_steps,
          i18n_key: i18n_key,
          output_flag: output_flag,
          artefact_config: artefact_config
        }.merge(extra)
      end

      def all = registry.keys
      def known?(script) = registry.key?(script)
      def for_backend(backend) = registry.select { |_, c| c[:backend] == backend.to_sym }.keys
      def user_selectable = registry.reject { |_, c| c[:internal] }.keys
      def publishable = registry.select { |_, c| c[:publishable] }.keys
      def backend_for(script) = config_for(script)&.fetch(:backend)
      def logical_name(script) = config_for(script)&.fetch(:logical_name)
      def prep_steps(script) = config_for(script)&.fetch(:prep_steps) || []
      def i18n_key(script) = config_for(script)&.fetch(:i18n_key)
      def artefact_config(script) = config_for(script)&.fetch(:artefact_config)
      def scripts_for_logical_name(name) = registry.select { |_, c| c[:logical_name] == name.to_sym }.keys
      def output_flag(script) = config_for(script)&.fetch(:output_flag, :output_file)
      def requires_input?(script) = config_for(script)&.fetch(:requires_input, true)

      private

        def registry = (@registry ||= {})
        def config_for(script) = registry[script]
    end

    register(HEALTH_CHECK,
             backend: :node,
             logical_name: :health_check,
             requires_input: false,
             i18n_key: "health_check_runner_ts",
             artefact_config: {
               output_basename: ->(_job) { "health-check.txt" },
               output_suffixes: [],
               default_input_path: nil,
               input_suffixes: []
             })

    register(CATEGORIZE,
             backend: :node,
             logical_name: :categorize,
             i18n_key: "categorization_runner_ts",
             artefact_config: {
               output_basename: ->(_job) { "categorization-output.csv" },
               output_suffixes: [],
               default_input_path: ->(job) {
                 File.join(Sensemaker::Paths.job_directory(job), "input.csv")
               },
               input_suffixes: []
             })

    register(ADVANCED,
             backend: :node,
             logical_name: :advanced,
             internal: true,
             prep_steps: [CATEGORIZE],
             i18n_key: "advanced_runner_ts",
             output_flag: :output_basename,
             artefact_config: {
               output_basename: ->(_job) { "output" },
               output_suffixes: %w[-summary.json -topic-stats.json -comments-with-scores.json],
               default_input_path: ->(job) {
                 File.join(Sensemaker::Paths.job_directory(job), "categorization-output.csv")
               },
               input_suffixes: []
             })

    register(SUMMARY,
             backend: :node,
             logical_name: :summary,
             publishable: true,
             output_flag: :output_basename,
             i18n_key: "runner_ts",
             artefact_config: {
               output_basename: ->(_job) { "output" },
               output_suffixes: %w[-summary.json -summary.html -summary.md -summaryAndSource.csv],
               default_input_path: ->(job) {
                 File.join(Sensemaker::Paths.job_directory(job), "input.csv")
               },
               input_suffixes: []
             })

    register(REPORT_UI,
             backend: :node,
             logical_name: :report,
             publishable: true,
             prep_steps: [ADVANCED],
             i18n_key: "sensemaking_report_ui",
             artefact_config: {
               output_basename: ->(_job) { "report.html" },
               output_suffixes: [],
               default_input_path: ->(job) {
                 File.join(Sensemaker::Paths.job_directory(job), "advanced-output")
               },
               input_suffixes: %w[-topic-stats.json -summary.json -comments-with-scores.json -metadata.json]
             })
  end
end
