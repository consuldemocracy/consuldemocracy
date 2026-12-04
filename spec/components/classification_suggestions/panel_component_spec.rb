require "rails_helper"

describe ClassificationSuggestions::PanelComponent do
  let(:resource_class) { Debate }
  let(:sdg_list_limit) { ClassificationSuggestions::ResponseNormalizer::MAX_SDGS }
  let(:tag_list_full_message) do
    I18n.t(
      "classification_suggestions.errors.messages.tag_list_full",
      count: Taggable::MAX_NUMBER_OF_TAGS
    )
  end
  let(:sdg_list_full_message) do
    I18n.t(
      "classification_suggestions.errors.messages.sdg_list_full",
      count: sdg_list_limit
    )
  end

  def build_response(categories: [], tags: [], sdgs: [], errors: [],
                     tag_list_full: false, sdg_list_full: false)
    ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.categories = categories
      response.tags = tags
      response.sdgs = sdgs
      response.tag_list_full = tag_list_full
      response.sdg_list_full = sdg_list_full
      response.errors.concat(errors)
    end
  end

  it "raises an ArgumentError for an unknown panel kind" do
    expect { ClassificationSuggestions::PanelComponent.new(kind: :unknown, resource_class: resource_class) }
      .to raise_error(ArgumentError, /Unknown panel kind/)
  end

  describe "initial hidden shell" do
    it "renders a hidden tags panel with loading and network error states" do
      render_inline ClassificationSuggestions::PanelComponent.new(kind: :tags, resource_class: resource_class)

      expect(page).to have_css ".classification-suggestions.classification-suggestions-tags.hide" \
                               "[role='region'][aria-label='Suggested categories and tags']" \
                               "[data-tag-list-limit='#{Taggable::MAX_NUMBER_OF_TAGS}']"
      expect(page).to have_css ".classification-suggestions-loading.hide", visible: :all
      expect(page).to have_css ".classification-suggestions-network-error.hide", visible: :all
      expect(page).to have_css ".classification-suggestions-body", visible: :all
    end

    it "renders a hidden SDGs panel without a tag list limit" do
      render_inline ClassificationSuggestions::PanelComponent.new(kind: :sdgs, resource_class: resource_class)

      expect(page).to have_css ".classification-suggestions.classification-suggestions-sdgs.hide" \
                               "[role='region'][aria-label='Suggested SDGs and targets']" \
                               "[data-sdg-list-limit='#{sdg_list_limit}']"
      expect(page).not_to have_css "[data-tag-list-limit]", visible: :all
    end
  end

  describe "tags panel with suggestions" do
    it "renders suggestions with accept and close actions" do
      response = build_response(categories: ["Culture"], tags: ["parks"])

      render_inline ClassificationSuggestions::PanelComponent.new(
        kind: :tags, resource_class: resource_class, suggestions: response
      )

      expect(page).not_to have_css ".classification-suggestions-tags.hide"
      expect(page).to have_css(
        ".classification-suggestions-tags[aria-labelledby='classification-suggestions-tags-title']"
      )
      expect(page).to have_css "h4#classification-suggestions-tags-title",
                               text: "Suggested categories and tags that align with your debate"
      expect(page).to have_button "Close"
      expect(page).to have_button "Accept all"
      expect(page).to have_css(
        "button.classification-suggestion[data-suggestion-type='category'][data-value='Culture']",
        text: "Culture"
      )
      expect(page).to have_css(
        "button.classification-suggestion[data-suggestion-type='tag'][data-value='parks']",
        text: "parks"
      )
      expect(page).to have_css(
        ".classification-suggestions-notice.callout.alert.hide[role='alert']",
        text: tag_list_full_message,
        visible: :all
      )
    end

    it "uses the Spanish resource name in the heading for Spanish users" do
      response = build_response(tags: ["parks"])

      I18n.with_locale(:es) do
        render_inline ClassificationSuggestions::PanelComponent.new(
          kind: :tags, resource_class: resource_class, suggestions: response
        )
      end

      expect(page).to have_css "h4#classification-suggestions-tags-title",
                               text: "Categorías y etiquetas sugeridas que se alinean con tu debate"
    end

    it "renders the tag limit message in place of suggestions when the tag list is full" do
      response = build_response(tag_list_full: true)

      render_inline ClassificationSuggestions::PanelComponent.new(
        kind: :tags, resource_class: resource_class, suggestions: response
      )

      expect(page).to have_css ".classification-suggestions-tags[data-list-full='true']"
      expect(page).to have_css ".classification-suggestions-notice.callout.alert[role='alert']",
                               text: tag_list_full_message
      expect(page).not_to have_css "button.classification-suggestion"
      expect(page).not_to have_button "Accept all"
      expect(page).to have_button "Close"
    end

    it "renders an empty info message when no categories or tags are returned" do
      render_inline ClassificationSuggestions::PanelComponent.new(
        kind: :tags, resource_class: resource_class, suggestions: build_response
      )

      expect(page).not_to have_css "[aria-labelledby]"
      expect(page).to have_css ".classification-suggestions-message.callout.primary[role='status']",
                               text: "No category or tag suggestions for this draft."
      expect(page).not_to have_button "Accept all"
    end

    it "renders an error callout when errors are present" do
      response = build_response(errors: ["Something went wrong."])

      render_inline ClassificationSuggestions::PanelComponent.new(
        kind: :tags, resource_class: resource_class, suggestions: response
      )

      expect(page).not_to have_css "[aria-labelledby]"
      expect(page).to have_css ".classification-suggestions-message.callout.alert[role='alert']",
                               text: "Something went wrong."
      expect(page).to have_button "Close"
      expect(page).not_to have_button "Accept all"
    end
  end

  describe "SDGs panel with suggestions" do
    it "formats goals, global targets, and local targets with their titles and reason tooltips" do
      create(:sdg_local_target, code: "1.1.1", title: "Local poverty target")
      response = build_response(
        sdgs: [
          { "code" => "3", "reason" => "Supports community health" },
          { "code" => "1.1", "reason" => "Reduces poverty" },
          { "code" => "1.1.1", "reason" => "Matches local plan" }
        ]
      )

      render_inline ClassificationSuggestions::PanelComponent.new(
        kind: :sdgs, resource_class: resource_class, suggestions: response
      )

      expect(page).to have_css(
        ".classification-suggestions-sdgs[aria-labelledby='classification-suggestions-sdgs-title']"
      )
      expect(page).to have_css "h4#classification-suggestions-sdgs-title",
                               text: "Suggested SDGs and targets that align with your debate"
      expect(page).not_to have_css ".classification-suggestions-notice", visible: :all

      goal_button = page.find("button[data-suggestion-type='sdg'][data-value='3']")
      expect(goal_button[:title]).to eq "Supports community health"
      expect(goal_button).to have_css ".classification-suggestion-code", text: "3"
      expect(goal_button).to have_css ".classification-suggestion-text", text: SDG::Goal[3].long_title

      target_button = page.find("button[data-suggestion-type='sdg'][data-value='1.1']")
      expect(target_button[:title]).to eq "Reduces poverty"
      expect(target_button).to have_css ".classification-suggestion-code", text: "1.1"
      expect(target_button).to have_css ".classification-suggestion-text", text: SDG::Target["1.1"].long_title

      local_button = page.find("button[data-suggestion-type='sdg'][data-value='1.1.1']")
      expect(local_button[:title]).to eq "Matches local plan"
      expect(local_button).to have_css ".classification-suggestion-code", text: "1.1.1"
      expect(local_button).to have_css ".classification-suggestion-text", text: "Local poverty target"
    end

    it "skips blank SDG codes and falls back to the raw code when no record exists" do
      response = build_response(
        sdgs: [
          { "code" => "", "reason" => "Blank" },
          { "code" => "99", "reason" => "Unknown goal" }
        ]
      )

      render_inline ClassificationSuggestions::PanelComponent.new(
        kind: :sdgs, resource_class: resource_class, suggestions: response
      )

      expect(page).to have_css "button.classification-suggestion", count: 1
      fallback_button = page.find("button[data-suggestion-type='sdg'][data-value='99']")
      expect(fallback_button).to have_text "99"
      expect(fallback_button[:title]).to eq "Unknown goal"
      expect(fallback_button).not_to have_css ".classification-suggestion-code"
    end

    it "renders the SDG limit message in place of suggestions when the SDG list is full" do
      render_inline ClassificationSuggestions::PanelComponent.new(
        kind: :sdgs, resource_class: resource_class, suggestions: build_response(sdg_list_full: true)
      )

      expect(page).to have_css ".classification-suggestions-sdgs" \
                               "[data-list-full='true']" \
                               "[data-sdg-list-limit='#{sdg_list_limit}']"
      expect(page).to have_css ".classification-suggestions-notice.callout.alert[role='alert']",
                               text: sdg_list_full_message
      expect(page).not_to have_css "button.classification-suggestion"
    end

    it "renders an empty info message when no SDGs are returned" do
      render_inline ClassificationSuggestions::PanelComponent.new(
        kind: :sdgs, resource_class: resource_class, suggestions: build_response
      )

      expect(page).to have_css ".classification-suggestions-message.callout.primary[role='status']",
                               text: "No SDG suggestions for this draft."
    end
  end
end
