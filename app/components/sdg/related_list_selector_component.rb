class SDG::RelatedListSelectorComponent < ApplicationComponent
  attr_reader :f, :ai_suggestions
  delegate :new_window_link_to, to: :helpers

  def initialize(form, ai_suggestions: false)
    @f = form
    @ai_suggestions = ai_suggestions
  end

  def sdg_related_suggestions
    goals_and_targets.map { |goal_or_target| suggestion_tag_for(goal_or_target) }
  end

  def goals_and_targets
    goals.map do |goal|
      global_and_local_targets = goal.targets + goal.local_targets
      [goal, global_and_local_targets.sort]
    end.flatten
  end

  def suggestion_tag_for(goal_or_target)
    {
      tag: goal_or_target.code_and_title.gsub(",", ""),
      display_text: text_for(goal_or_target),
      title: goal_or_target.long_title,
      value: goal_or_target.code
    }
  end

  def render?
    SDG::ProcessEnabled.new(f.object).enabled?
  end

  def show_classification_suggestions?
    ai_suggestions &&
      ::Llm::Config.configured? &&
      Setting["llm.use_ai_classification_suggestions"].present?
  end

  private

    def goals
      SDG::Goal.order(:code)
    end

    def goal_field(checkbox_form)
      goal = checkbox_form.object

      checkbox_form.check_box(data: { code: goal.code }) +
        checkbox_form.label { render(SDG::Goals::IconComponent.new(goal)) }
    end

    def text_for(goal_or_target)
      if goal_or_target.class.name == "SDG::Goal"
        t("sdg.related_list_selector.goal_identifier", code: goal_or_target.code)
      else
        goal_or_target.code
      end
    end

    def relatable_name
      f.object.model_name.human.downcase
    end
end
