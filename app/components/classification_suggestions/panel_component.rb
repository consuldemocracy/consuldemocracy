class ClassificationSuggestions::PanelComponent < ApplicationComponent
  KINDS = %i[tags sdgs].freeze

  attr_reader :kind, :resource_class, :suggestions

  def initialize(kind:, resource_class:, suggestions: nil)
    @kind = kind.to_sym
    raise ArgumentError, "Unknown panel kind: #{kind.inspect}" unless KINDS.include?(@kind)

    @resource_class = resource_class
    @suggestions = suggestions
  end

  private

    def tags_panel?
      kind == :tags
    end

    def errors?
      suggestions.present? && suggestions.errors.any?
    end

    def show_suggestions?
      suggestions.present? && !errors? && items.any?
    end

    def wrapper_attributes
      attrs = {
        class: wrapper_classes,
        role: "region",
        aria: {
          label: region_label,
          labelledby: (title_id if show_suggestions?)
        }.compact
      }
      attrs[:data] = data_attributes
      attrs
    end

    def data_attributes
      if tags_panel?
        { tag_list_limit: tag_list_limit, list_full: list_full? }
      else
        { sdg_list_limit: sdg_list_limit, list_full: list_full? }
      end
    end

    def list_full?
      suggestions.present? && (tags_panel? ? suggestions.tag_list_full : suggestions.sdg_list_full)
    end

    def wrapper_classes
      classes = ["classification-suggestions", "classification-suggestions-#{kind}"]
      classes << "hide" if suggestions.nil?
      classes.join(" ")
    end

    def region_label
      if tags_panel?
        t("classification_suggestions.tags_region")
      else
        t("classification_suggestions.sdgs_region")
      end
    end

    def title_id
      "classification-suggestions-#{kind}-title"
    end

    def title
      if tags_panel?
        t("classification_suggestions.tags_title", record: resource_name)
      else
        t("classification_suggestions.sdgs_title", record: resource_name)
      end
    end

    def resource_name
      resource_class.model_name.human.downcase
    end

    def empty_message
      if tags_panel?
        t("classification_suggestions.empty_tags")
      else
        t("classification_suggestions.empty_sdgs")
      end
    end

    def error_message
      suggestions.errors.join(" ")
    end

    def tag_list_limit
      Taggable::MAX_NUMBER_OF_TAGS
    end

    def sdg_list_limit
      ClassificationSuggestions::ResponseNormalizer::MAX_SDGS
    end

    def tag_list_full_message
      t("classification_suggestions.errors.messages.tag_list_full", count: tag_list_limit)
    end

    def list_full_message
      if tags_panel?
        tag_list_full_message
      else
        t("classification_suggestions.errors.messages.sdg_list_full", count: sdg_list_limit)
      end
    end

    def close_button
      tag.button(
        tag.span("×", aria: { hidden: true }),
        type: "button",
        class: "close-button classification-dismiss",
        aria: { label: t("classification_suggestions.close") }
      )
    end

    def items
      @items ||= if suggestions.nil? || errors?
                   []
                 elsif tags_panel?
                   tag_items
                 else
                   sdg_items
                 end
    end

    def tag_items
      category_items = Array(suggestions.categories).map do |name|
        { type: "category", value: name, label: name, tooltip: name }
      end
      free_tag_items = Array(suggestions.tags).map do |name|
        { type: "tag", value: name, label: name, tooltip: name }
      end

      category_items + free_tag_items
    end

    def sdg_items
      sdgs = Array(suggestions.sdgs).filter_map do |sdg|
        if sdg.is_a?(Hash)
          data = sdg.with_indifferent_access
          code = data[:code].to_s.strip
          next if code.blank?

          { code: code, reason: data[:reason].presence }
        else
          code = sdg.to_s.strip
          next if code.blank?

          { code: code, reason: nil }
        end
      end

      titles_by_code = sdg_titles_by_code(sdgs.map { |sdg| sdg[:code] })

      sdgs.map do |sdg|
        code = sdg[:code]
        sdg_title = titles_by_code[code]
        label = sdg_title ? "#{code} #{sdg_title}" : code

        {
          type: "sdg",
          value: code,
          label: label,
          code: (code if sdg_title),
          sdg_title: sdg_title,
          tooltip: sdg[:reason] || label
        }
      end
    end

    def sdg_titles_by_code(codes)
      return {} if codes.empty?

      goal_codes, target_codes = codes.uniq.partition { |code| !code.include?(".") }
      local_target_codes, global_target_codes = target_codes.partition { |code| code.split(".")[2] }
      titles = {}

      numeric_goal_codes = goal_codes.filter_map { |code| Integer(code, 10, exception: false) }
      if numeric_goal_codes.any?
        SDG::Goal.where(code: numeric_goal_codes).find_each do |goal|
          titles[goal.code.to_s] = goal.long_title
        end
      end

      if global_target_codes.any?
        SDG::Target.where(code: global_target_codes).includes(:goal).find_each do |target|
          titles[target.code.to_s] = target.long_title
        end
      end

      if local_target_codes.any?
        SDG::LocalTarget.where(code: local_target_codes).includes(:translations).find_each do |local_target|
          titles[local_target.code.to_s] = local_target.long_title
        end
      end

      titles
    end
end
