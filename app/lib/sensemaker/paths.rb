# frozen_string_literal: true

module Sensemaker
  module Paths
    def self.sensemaker_package_folder
      if Rails.env.test?
        Rails.root.join("tmp/sensemaker_test_folder/package")
      else
        Rails.root.join("node_modules/@cosla/sensemaking-tools")
      end
    end

    def self.sensemaker_folder
      if Rails.env.test?
        Rails.root.join("tmp/sensemaker_test_folder")
      else
        Rails.root.join("vendor/sensemaking-tools")
      end
    end

    def self.sensemaker_relative_data_folder
      if Rails.env.test?
        "tmp/sensemaker_test_folder/data"
      else
        Tenant.current_secrets.sensemaker_data_folder
      end
    end

    def self.sensemaker_data_folder
      Rails.root.join(sensemaker_relative_data_folder)
    end

    def self.job_directory(job)
      File.join(sensemaker_data_folder, "job-#{job.id}")
    end

    def self.relative_job_directory(job)
      File.join(sensemaker_relative_data_folder, "job-#{job.id}")
    end

    def self.report_ui_folder
      if Rails.env.test?
        Rails.root.join("tmp/sensemaker_test_folder/report-ui")
      else
        Rails.root.join("node_modules/@cosla/sensemaking-report-ui")
      end
    end
  end
end
