require "rails_helper"

describe "Classification suggestions" do
  before do
    Setting["llm.provider"] = "OpenAI"
    Setting["llm.model"] = "gpt-4o"
    Setting["llm.use_ai_classification_suggestions"] = true
    Setting["feature.sdg"] = false
  end

  scenario "restores a suggested tag after it is removed from the list" do
    llm_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = ["parks"]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."

    click_button "Suggest tags"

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

    llm_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.categories = ["Sustainability"]
      response.tags = ["parks"]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."

    click_button "Suggest tags"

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

  scenario "shows an empty tags message when there are no suggestions" do
    llm_response = ClassificationSuggestions::Llm::Client::Response.new
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."

    click_button "Suggest tags"

    within ".classification-suggestions-tags" do
      expect(page).to have_css ".callout.primary[role='status']",
                               text: "No category or tag suggestions for this draft."
    end
  end

  scenario "shows a tag list full error when the list already has six tags" do
    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."
    fill_in_tag_list "one, two, three, four, five, six"

    click_button "Suggest tags"

    within ".classification-suggestions-tags" do
      expect(page).to have_css ".callout.alert[role='alert']",
                               text: "You have already added the maximum of 6 tags. " \
                                     "Remove some to make room for new suggestions."
    end
  end

  scenario "shows the tag list full message alongside SDG suggestions" do
    Setting["feature.sdg"] = true
    Setting["sdg.process.debates"] = true

    llm_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tag_list_full = true
      response.sdgs = [{ "code" => "3", "reason" => "Supports community health" }]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."
    fill_in_tag_list "one, two, three, four, five, six"

    click_button "Suggest tags"

    within ".classification-suggestions-tags" do
      expect(page).to have_css ".callout.alert[role='alert']",
                               text: "You have already added the maximum of 6 tags. " \
                                     "Remove some to make room for new suggestions."
      expect(page).not_to have_button "Accept all"
    end

    within ".classification-suggestions-sdgs" do
      expect(page).to have_button "3 #{SDG::Goal[3].long_title}"
    end
  end

  scenario "requests new suggestions once a full tag list has a free slot" do
    Setting["feature.sdg"] = true
    Setting["sdg.process.debates"] = true

    full_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tag_list_full = true
      response.sdgs = [{ "code" => "3", "reason" => "Supports community health" }]
    end
    parks_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = ["parks"]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call)
      .and_return(full_response, parks_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."
    fill_in_tag_list "one, two, three, four, five, six"

    click_button "Suggest tags"

    expect(page).to have_css ".classification-suggestions-tags[data-list-full='true']"
    expect(page).to have_button "3 #{SDG::Goal[3].long_title}"

    remove_tag_list_tag "six"

    expect(page).to have_css ".classification-suggestions-tags.hide", visible: :all

    click_button "Suggest tags"

    expect(page).to have_button "parks"
    expect(ClassificationSuggestions::Llm::Client).to have_received(:call).twice
  end

  scenario "shows an inline notice when applying a suggestion would exceed six tags" do
    llm_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = %w[parks trees]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."
    fill_in_tag_list "one, two, three, four, five"

    click_button "Suggest tags"

    expect(page).to have_button "parks"
    expect(page).to have_button "trees"

    click_button "parks"

    expect(page).to have_css ".item[data-value='parks']"
    expect(page).not_to have_button "parks"
    expect(page).to have_button "trees"

    click_button "trees"

    expect(page).to have_css ".classification-suggestions-notice.callout.alert[role='alert']",
                             text: "You have already added the maximum of 6 tags. " \
                                   "Remove some to make room for new suggestions."
    expect(page).to have_button "trees"
    expect(page).not_to have_css ".item[data-value='trees']"
    expect(page).to have_css ".taggable-fields .item", count: 6

    remove_tag_list_tag "parks"

    expect(page).not_to have_css ".classification-suggestions-notice"
    expect(page).to have_button "trees"

    click_button "trees"

    expect(page).to have_css ".item[data-value='trees']"
    expect(page).not_to have_button "trees"
  end

  scenario "stops Accept all at the tag limit and keeps remaining suggestions" do
    llm_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = %w[parks trees]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."
    fill_in_tag_list "one, two, three, four, five"

    click_button "Suggest tags"

    within ".classification-suggestions-tags" do
      click_button "Accept all"
    end

    expect(page).to have_css ".item[data-value='parks']"
    expect(page).not_to have_css ".item[data-value='trees']"
    expect(page).to have_css ".taggable-fields .item", count: 6
    expect(page).to have_css ".classification-suggestions-notice.callout.alert[role='alert']",
                             text: "You have already added the maximum of 6 tags. " \
                                   "Remove some to make room for new suggestions."
    expect(page).to have_button "trees"
  end

  scenario "keeps a dismissed panel closed when tags are edited manually" do
    llm_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = ["parks"]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."

    click_button "Suggest tags"

    expect(page).to have_button "parks"

    within ".classification-suggestions-tags" do
      click_button "Close"
    end

    expect(page).not_to have_css ".classification-suggestions-tags"

    fill_in_tag_list "trees"

    expect(page).to have_css ".item[data-value='trees']"
    expect(page).not_to have_css ".classification-suggestions-tags"

    click_button "Suggest tags"

    expect(page).to have_css ".classification-suggestions-tags"
    expect(page).to have_button "parks"
    expect(ClassificationSuggestions::Llm::Client).to have_received(:call).once
  end

  scenario "requests new suggestions after the draft changes" do
    parks_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = ["parks"]
    end
    libraries_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = ["libraries"]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call)
      .and_return(parks_response, libraries_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."

    click_button "Suggest tags"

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
    llm_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = ["parks"]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."

    click_button "Suggest tags"

    expect(page).to have_button "parks"

    fill_in_tag_list "PARKS"

    expect(page).to have_css ".item[data-value='PARKS']"
    expect(page).not_to have_button "parks"
  end

  scenario "applies and restores suggested SDGs on a form with SDGs enabled" do
    Setting["feature.sdg"] = true
    Setting["sdg.process.debates"] = true

    llm_response = ClassificationSuggestions::Llm::Client::Response.new.tap do |response|
      response.tags = ["parks"]
      response.sdgs = [
        { "code" => "3", "reason" => "Supports community health" },
        { "code" => "11.7", "reason" => "Accessible green public spaces" }
      ]
    end
    allow(ClassificationSuggestions::Llm::Client).to receive(:call).and_return(llm_response)

    login_as(create(:user))
    visit new_debate_path

    fill_in "Debate title", with: "More green spaces"
    fill_in_ckeditor "Initial debate text", with: "We need parks and trees in every neighbourhood."

    click_button "Suggest tags"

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

      find(".item[data-value='3'] .remove").click

      expect(page).not_to have_css ".item[data-value='3']"
      expect(find("input[data-code='3']")).not_to be_checked
      expect(page).to have_button "3 #{SDG::Goal[3].long_title}"
    end
  end
end
