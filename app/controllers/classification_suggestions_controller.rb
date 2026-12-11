class ClassificationSuggestionsController < ApplicationController
  RESOURCE_TYPES = %w[Proposal Debate Budget::Investment].freeze

  before_action :authenticate_user!
  skip_authorization_check

  rate_limit to: 10,
             within: 15.minutes,
             by: -> { current_user.id },
             only: :create,
             with: -> { render_rate_limit_response }

  def create
    return head :bad_request unless RESOURCE_TYPES.include?(params[:resource_type])

    @resource_class = params[:resource_type].constantize
    @suggestions = ClassificationSuggestions::Llm::Client.call(
      title: draft_params[:title],
      description: draft_params[:description],
      summary: draft_params[:summary],
      selected_tags: selected_tags,
      selected_sdgs: selected_sdgs,
      locale: I18n.locale,
      resource_type: params[:resource_type]
    )

    render "classification_suggestions/create"
  end

  private

    def render_rate_limit_response
      @suggestions = ClassificationSuggestions::Llm::Client::Response.new
      @suggestions.errors << I18n.t("classification_suggestions.errors.messages.rate_limit_exceeded")

      render "classification_suggestions/create"
    end

    def draft_params
      @draft_params ||= extract_draft_params
    end

    def resource_params
      @resource_params ||= params.require(params[:resource_type].parameterize.underscore)
    end

    def extract_draft_params
      translation = translation_params

      {
        title: translation[:title] || resource_params[:title],
        description: translation[:description] || resource_params[:description],
        summary: translation[:summary] || resource_params[:summary]
      }
    end

    def translation_params
      entries = Array(resource_params[:translations_attributes]&.values)
      active = entries.reject { |entry| ActiveModel::Type::Boolean.new.cast(entry[:_destroy]) }

      active.find { |entry| entry[:locale] == I18n.locale.to_s } ||
        active.find { |entry| entry[:title].present? } ||
        {}
    end

    def selected_tags
      ActsAsTaggableOn::TagList.new.add(resource_params[:tag_list].to_s, parse: true).to_a
    end

    def selected_sdgs
      resource_params[:related_sdg_list].to_s.split(",").map(&:strip).compact_blank
    end
end
