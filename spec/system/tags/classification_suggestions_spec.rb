require "rails_helper"

describe "Classification suggestions" do
  def classification_response(**attrs)
    ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      attrs.each { |key, value| response.public_send("#{key}=", value) }
    end
  end

  def stub_classification_response(*responses)
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(*responses)
  end

  def visit_new_debate_and_suggest(tag_list: nil)
    login_as(create(:user))
    visit new_debate_path
    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text",
                     with: "We need parks and trees in every neighbourhood."
    fill_in_tag_list(tag_list) if tag_list
    click_button "Suggest tags"
  end

  def full_tag_list
    Array.new(Taggable::MAX_NUMBER_OF_TAGS) { |i| "tag#{i + 1}" }.join(", ")
  end

  def almost_full_tag_list
    Array.new(Taggable::MAX_NUMBER_OF_TAGS - 1) { |i| "tag#{i + 1}" }.join(", ")
  end

  def tag_list_full_message
    I18n.t(
      "classification_suggestions.errors.messages.tag_list_full",
      count: Taggable::MAX_NUMBER_OF_TAGS
    )
  end

  before do
    Setting["llm.provider"] = "OpenAI"
    Setting["llm.model"] = "gpt-4o"
    Setting["llm.use_ai_classification_suggestions"] = true
    Setting["feature.sdg"] = false
  end

  scenario "restores a suggested tag after it is removed from the list" do
    stub_classification_response(classification_response(tags: ["parks"]))
    visit_new_debate_and_suggest

    expect(page).to have_css ".classification-suggestions-tags"
    expect(page).to have_button "parks"

    click_button "parks"

    expect(page).to have_css ".item[data-value='parks']"
    expect(page).not_to have_button "parks"

    remove_tag_list_tag "parks"

    expect(page).not_to have_css ".item[data-value='parks']"
    expect(page).to have_css ".classification-suggestions-tags"
    expect(page).to have_button "parks"
  end

  scenario "hides a suggested category when selected from the category list" do
    create(:tag, :category, name: "Sustainability")
    stub_classification_response(
      classification_response(categories: ["Sustainability"], tags: ["parks"])
    )
    visit_new_debate_and_suggest

    expect(page).to have_button "Sustainability"
    expect(page).to have_button "parks"

    find("label", exact_text: "Sustainability").click

    expect(page).to have_css ".item[data-value='Sustainability']"
    expect(page).to have_checked_field "Sustainability"
    expect(page).not_to have_button "Sustainability"
    expect(page).to have_button "parks"

    remove_tag_list_tag "Sustainability"

    expect(page).to have_unchecked_field "Sustainability"
    expect(page).to have_button "Sustainability"
    expect(page).to have_button "parks"
  end

  scenario "shows a tag list full error when the list is already full" do
    visit_new_debate_and_suggest(tag_list: full_tag_list)

    within ".classification-suggestions-tags" do
      expect(page).to have_css ".callout.alert[role='alert']", text: tag_list_full_message
    end
  end

  scenario "shows an inline notice when applying a suggestion would exceed the tag limit" do
    stub_classification_response(classification_response(tags: %w[parks trees]))
    visit_new_debate_and_suggest(tag_list: almost_full_tag_list)

    expect(page).to have_button "parks"
    expect(page).to have_button "trees"

    click_button "parks"

    expect(page).to have_css ".item[data-value='parks']"
    expect(page).not_to have_button "parks"
    expect(page).to have_button "trees"

    click_button "trees"

    expect(page).to have_css ".classification-suggestions-notice.callout.alert[role='alert']",
                             text: tag_list_full_message
    expect(page).to have_button "trees"
    expect(page).not_to have_css ".item[data-value='trees']"
    expect(page).to have_css ".taggable-fields .item", count: Taggable::MAX_NUMBER_OF_TAGS

    remove_tag_list_tag "parks"

    expect(page).not_to have_css ".classification-suggestions-notice"
    expect(page).to have_button "trees"

    click_button "trees"

    expect(page).to have_css ".item[data-value='trees']"
    expect(page).not_to have_button "trees"
  end

  scenario "stops Accept all at the tag limit and keeps remaining suggestions" do
    stub_classification_response(classification_response(tags: %w[parks trees]))
    visit_new_debate_and_suggest(tag_list: almost_full_tag_list)

    within ".classification-suggestions-tags" do
      click_button "Accept all"
    end

    expect(page).to have_css ".item[data-value='parks']"
    expect(page).not_to have_css ".item[data-value='trees']"
    expect(page).to have_css ".taggable-fields .item", count: Taggable::MAX_NUMBER_OF_TAGS
    expect(page).to have_css ".classification-suggestions-notice.callout.alert[role='alert']",
                             text: tag_list_full_message
    expect(page).to have_button "trees"
  end

  scenario "keeps a dismissed panel closed when tags are edited manually" do
    stub_classification_response(classification_response(tags: ["parks"]))
    visit_new_debate_and_suggest

    expect(page).to have_button "parks"

    within ".classification-suggestions-tags" do
      click_button "Close"
    end

    expect(page).not_to have_css ".classification-suggestions-tags"

    fill_in_tag_list "trees"

    expect(page).to have_css ".item[data-value='trees']"
    expect(page).not_to have_css ".classification-suggestions-tags"
  end

  scenario "restores cached suggestions when the draft is unchanged" do
    stub_classification_response(classification_response(tags: ["parks"]))
    visit_new_debate_and_suggest

    expect(page).to have_button "parks"

    within ".classification-suggestions-tags" do
      click_button "Close"
    end

    click_button "Suggest tags"

    expect(page).to have_css ".classification-suggestions-tags"
    expect(page).to have_button "parks"
    expect(ClassificationSuggestions::Llm::Client).to have_received(:call).once
  end

  scenario "requests new suggestions after the draft changes" do
    stub_classification_response(
      classification_response(tags: ["parks"]),
      classification_response(tags: ["libraries"])
    )
    visit_new_debate_and_suggest

    expect(page).to have_button "parks"

    within ".classification-suggestions-tags" do
      click_button "Close"
    end

    fill_in "Debate title", with: "More public libraries"
    fill_in_ckeditor "Initial debate text", with: "We need libraries and reading rooms nearby."

    click_button "Suggest tags"

    expect(page).to have_button "libraries"
    expect(page).not_to have_button "parks"
    expect(ClassificationSuggestions::Llm::Client).to have_received(:call).twice
  end

  scenario "hides a suggested tag typed manually in a different case" do
    stub_classification_response(classification_response(tags: ["parks"]))
    visit_new_debate_and_suggest

    expect(page).to have_button "parks"

    fill_in_tag_list "PARKS"

    expect(page).to have_css ".item[data-value='PARKS']"
    expect(page).not_to have_button "parks"
  end

  context "with SDGs enabled" do
    before do
      Setting["feature.sdg"] = true
      Setting["sdg.process.debates"] = true
    end

    scenario "shows the tag list full message alongside SDG suggestions" do
      stub_classification_response(
        classification_response(
          tag_list_full: true,
          sdgs: [{ "code" => "3", "reason" => "Supports community health" }]
        )
      )
      visit_new_debate_and_suggest(tag_list: full_tag_list)

      within ".classification-suggestions-tags" do
        expect(page).to have_css ".callout.alert[role='alert']", text: tag_list_full_message
        expect(page).not_to have_button "Accept all"
      end

      within ".classification-suggestions-sdgs" do
        expect(page).to have_button "3 #{SDG::Goal[3].long_title}"
      end
    end

    scenario "requests new suggestions once a full tag list has a free slot" do
      stub_classification_response(
        classification_response(
          tag_list_full: true,
          sdgs: [{ "code" => "3", "reason" => "Supports community health" }]
        ),
        classification_response(tags: ["parks"])
      )
      visit_new_debate_and_suggest(tag_list: full_tag_list)

      expect(page).to have_css ".classification-suggestions-tags[data-list-full='true']"
      expect(page).to have_button "3 #{SDG::Goal[3].long_title}"

      remove_tag_list_tag "tag#{Taggable::MAX_NUMBER_OF_TAGS}"

      expect(page).to have_css ".classification-suggestions-tags.hide", visible: :all

      click_button "Suggest tags"

      expect(page).to have_button "parks"
      expect(ClassificationSuggestions::Llm::Client).to have_received(:call).twice
    end

    scenario "applies and restores suggested SDGs" do
      stub_classification_response(
        classification_response(
          tags: ["parks"],
          sdgs: [
            { "code" => "3", "reason" => "Supports community health" },
            { "code" => "11.7", "reason" => "Accessible green public spaces" }
          ]
        )
      )
      visit_new_debate_and_suggest

      within ".classification-suggestions-sdgs" do
        expect(page).to have_button "3 #{SDG::Goal[3].long_title}"
        expect(page).to have_button "11.7 #{SDG::Target["11.7"].long_title}"

        click_button "3 #{SDG::Goal[3].long_title}"
      end

      within ".sdg-related-list-selector" do
        expect(page).to have_css ".item[data-value='3']"
        expect(find("input[data-code='3']")).to be_checked
        expect(page).to have_css ".help-section", text: SDG::Goal[3].long_title
        expect(page).not_to have_button "3 #{SDG::Goal[3].long_title}"

        remove_sdg_goal_or_target_tag "3"

        expect(page).not_to have_css ".item[data-value='3']"
        expect(find("input[data-code='3']")).not_to be_checked
        expect(page).to have_button "3 #{SDG::Goal[3].long_title}"
      end
    end
  end
end
