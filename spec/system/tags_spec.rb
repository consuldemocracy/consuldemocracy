require "rails_helper"

describe "Tags" do
  scenario "Index" do
    earth = create(:debate, tag_list: "Medio Ambiente")
    money = create(:debate, tag_list: "Economía")

    visit debates_path

    within "#debate_#{earth.id}" do
      expect(page).to have_content "Medio Ambiente"
    end

    within "#debate_#{money.id}" do
      expect(page).to have_content "Economía"
    end
  end

  scenario "Filtered" do
    debate1 = create(:debate, tag_list: "Salud")
    debate2 = create(:debate, tag_list: "salud")
    debate3 = create(:debate, tag_list: "Hacienda")
    debate4 = create(:debate, tag_list: "Hacienda")

    visit debates_path
    first(:link, "Salud").click

    within("#debates") do
      expect(page).to have_css(".debate", count: 2)
      expect(page).to have_content(debate1.title)
      expect(page).to have_content(debate2.title)
      expect(page).not_to have_content(debate3.title)
      expect(page).not_to have_content(debate4.title)
    end

    visit debates_path(search: "salud")

    within("#debates") do
      expect(page).to have_css(".debate", count: 2)
      expect(page).to have_content(debate1.title)
      expect(page).to have_content(debate2.title)
      expect(page).not_to have_content(debate3.title)
      expect(page).not_to have_content(debate4.title)
    end
  end

  scenario "Show" do
    debate = create(:debate, tag_list: "Hacienda, Economía")

    visit debate_path(debate)

    expect(page).to have_content "Economía"
    expect(page).to have_content "Hacienda"
  end

  scenario "Create" do
    user = create(:user)
    login_as(user)

    visit new_debate_path
    fill_in_new_debate_title with: "Title"
    fill_in_ckeditor "Initial debate text", with: "Description"
    check "debate_terms_of_service"

    fill_in_tag_list "Impuestos, Economía, Hacienda"

    click_button "Start a debate"

    expect(page).to have_content "Debate created successfully."
    expect(page).to have_content "Economía"
    expect(page).to have_content "Hacienda"
    expect(page).to have_content "Impuestos"
  end

  scenario "Does not create a tag for a mid-text or composing comma" do
    login_as(create(:user))

    visit new_debate_path

    execute_script(<<~JS, find_field("Tags"))
      var input = arguments[0];

      input.focus();
      input.value = "wa,ter";
      input.dispatchEvent(new InputEvent("input", {
        bubbles: true,
        data: ",",
        inputType: "insertText"
      }));
    JS

    expect(page).not_to have_css ".taggable-fields .item"
    expect(find_field("Tags").value).to eq "wa,ter"

    execute_script(<<~JS, find_field("Tags"))
      var input = arguments[0];

      input.focus();
      input.value = "water,";
      input.dispatchEvent(new InputEvent("input", {
        bubbles: true,
        data: ",",
        inputType: "insertCompositionText",
        isComposing: true
      }));
    JS

    expect(page).not_to have_css ".taggable-fields .item"
    expect(find_field("Tags").value).to eq "water,"
  end

  scenario "Create with too many tags" do
    user = create(:user)
    login_as(user)

    visit new_debate_path
    fill_in_new_debate_title with: "Title"
    fill_in_ckeditor "Initial debate text", with: "Description"
    check "debate_terms_of_service"

    fill_in_tag_list "Impuestos, Economía, Hacienda, Sanidad, Educación, Política, Igualdad"

    click_button "Start a debate"

    expect(page).to have_content error_message
    expect(page).to have_content "tags must be less than or equal to 6"
  end

  scenario "Keeps tags and categories after a validation error" do
    create(:tag, :category, name: "Education")
    create(:tag, :category, name: "Health")
    login_as(create(:user))

    visit new_debate_path
    fill_in_ckeditor "Initial debate text", with: "A description with enough characters"
    check "debate_terms_of_service"
    find("label", exact_text: "Education").click
    fill_in_tag_list "Schools, Benches, Parks"

    click_button "Start a debate"

    expect(page).to have_content error_message
    expect(page).to have_checked_field "Education"
    expect(page).to have_unchecked_field "Health"

    within(".taggable-fields") do
      expect(page).to have_css ".item", count: 4
      expect(page).to have_css ".item[data-value='Education']", text: "Education"
      expect(page).to have_css ".item[data-value='Schools']", text: "Schools"
      expect(page).to have_css ".item[data-value='Benches']", text: "Benches"
      expect(page).to have_css ".item[data-value='Parks']", text: "Parks"
    end

    expect(find("#debate_tag_list", visible: :all).value.split(",")).to match_array(
      ["Education", "Schools", "Benches", "Parks"]
    )
  end

  scenario "Create without JavaScript", :no_js do
    login_as(create(:user))

    visit new_debate_path

    expect(page).to have_css ".taggable-fields .help-text",
                             text: "Enter the tags you would like to use, separated by commas (',')"
    expect(page).not_to have_css ".taggable-fields input[placeholder]"
    expect(find_field("Tags")["aria-describedby"]).to eq "debate_tag_list_help_text"

    fill_in "Debate title", with: "Title"
    fill_in "Initial debate text", with: "Description"
    fill_in "Tags", with: "Taxes, Economy"
    check "I agree to the Privacy Policy and the Terms and conditions of use"

    click_button "Start a debate"

    expect(page).to have_content "Debate created successfully."
    expect(page).to have_link "Taxes"
    expect(page).to have_link "Economy"
  end

  scenario "Create with a tag not followed by a comma" do
    create(:tag, name: "Drinking water")
    login_as(create(:user))

    visit new_debate_path
    fill_in_new_debate_title with: "Title"
    fill_in_ckeditor "Initial debate text", with: "Description"
    check "I agree to the Privacy Policy and the Terms and conditions of use"
    fill_in "Tags", with: "Taxes"
    find_field("Tags").send_keys :tab

    expect(page).to have_css ".item[data-value='Taxes']"

    fill_in "Tags", with: "water"

    expect(page).to have_css ".ts-dropdown [data-value='Drinking water']"

    click_button "Start a debate"

    expect(page).to have_content "Debate created successfully."

    within(".tags") do
      expect(page).to have_link count: 2
      expect(page).to have_link "Taxes"
      expect(page).to have_link "water"
      expect(page).not_to have_link "Drinking water"
    end
  end

  scenario "Preloads suggestions and finds tags by substring, accent and words" do
    create(:debate, tag_list: "Agua potable, Educación")
    login_as(create(:user))

    visit new_debate_path

    tag_list = find("#debate_tag_list", visible: :all)

    expect(JSON.parse(tag_list["data-suggestions-list"])).to include("Agua potable", "Educación")

    fill_in "Tags", with: "table"

    expect(page).to have_css ".ts-dropdown [data-value='Agua potable']"

    fill_in "Tags", with: "educacion"

    expect(page).to have_css ".ts-dropdown [data-value='Educación']"

    fill_in "Tags", with: "agua pot"

    expect(page).to have_css ".ts-dropdown [data-value='Agua potable']"
  end

  scenario "Create with a suggested tag" do
    create(:tag, name: "Health")
    login_as(create(:user))

    visit new_debate_path
    fill_in_new_debate_title with: "Title"
    fill_in_ckeditor "Initial debate text", with: "Description"
    check "I agree to the Privacy Policy and the Terms and conditions of use"
    fill_in "Tags", with: "Hea"

    within(".ts-dropdown") { find("[data-value='Health']").click }

    expect(page).to have_css ".item[data-value='Health']"

    click_button "Start a debate"

    expect(page).to have_content "Debate created successfully."
    expect(page).to have_link "Health"
  end

  scenario "Create the typed tag with Enter while suggestions are shown" do
    create(:tag, name: "Drinking water")
    login_as(create(:user))

    visit new_debate_path
    fill_in_new_debate_title with: "Title"
    fill_in_ckeditor "Initial debate text", with: "Description"
    check "I agree to the Privacy Policy and the Terms and conditions of use"
    fill_in "Tags", with: "drink"

    expect(page).to have_css ".ts-dropdown [data-value='Drinking water']"

    find_field("Tags").send_keys :enter

    expect(page).to have_css ".taggable-fields .item", count: 1
    expect(page).to have_css ".item[data-value='drink']"

    click_button "Start a debate"

    expect(page).to have_content "Debate created successfully."

    within(".tags") do
      expect(page).to have_link count: 1
      expect(page).to have_link "drink"
    end
  end

  scenario "Create with a suggested tag chosen with the keyboard" do
    create(:tag, name: "Drinking water")
    login_as(create(:user))

    visit new_debate_path
    fill_in_new_debate_title with: "Title"
    fill_in_ckeditor "Initial debate text", with: "Description"
    check "I agree to the Privacy Policy and the Terms and conditions of use"
    fill_in "Tags", with: "drink"

    expect(page).to have_css ".ts-dropdown [data-value='Drinking water']"

    find_field("Tags").send_keys :down, :enter

    expect(page).to have_css ".taggable-fields .item", count: 1
    expect(page).to have_css ".item[data-value='Drinking water']"

    click_button "Start a debate"

    expect(page).to have_content "Debate created successfully."

    within(".tags") do
      expect(page).to have_link count: 1
      expect(page).to have_link "Drinking water"
    end
  end

  scenario "Create reuses an existing tag regardless of case" do
    create(:tag, name: "Drinking water")
    login_as(create(:user))

    visit new_debate_path
    fill_in_new_debate_title with: "Title"
    fill_in_ckeditor "Initial debate text", with: "Description"
    check "I agree to the Privacy Policy and the Terms and conditions of use"
    fill_in "Tags", with: "drinking water"

    expect(page).to have_css ".ts-dropdown [data-value='Drinking water']"
    expect(page).not_to have_css ".ts-dropdown .create"

    find_field("Tags").send_keys :enter

    expect(page).to have_css ".taggable-fields .item", count: 1
    expect(page).to have_css ".item[data-value='Drinking water']"

    click_button "Start a debate"

    expect(page).to have_content "Debate created successfully."

    within(".tags") do
      expect(page).to have_link count: 1
      expect(page).to have_link "Drinking water"
    end
  end

  scenario "Update keeps tags with quotes, apostrophes and accents" do
    debate = create(:debate, tag_list: ["Say \"hi\"", "It's fine", "Economía"])

    login_as(debate.author)
    visit edit_debate_path(debate)

    expect(page).to have_css ".taggable-fields .item", count: 3

    click_button "Save changes"

    expect(page).to have_content "Debate updated successfully."

    within(".tags") do
      expect(page).to have_link count: 3
      expect(page).to have_link "Say \"hi\""
      expect(page).to have_link "It's fine"
      expect(page).to have_link "Economía"
    end
  end

  scenario "Renders tag chips as text even when the name looks like HTML" do
    debate = create(:debate, tag_list: "Economy")
    login_as(debate.author)
    visit edit_debate_path(debate)

    fill_in_tag_list "<b>bold</b>"

    within(".taggable-fields") do
      expect(page).to have_css ".item", text: "<b>bold</b>"
      expect(page).not_to have_css ".item b"
    end
  end

  scenario "Hides the original tags input from assistive technologies" do
    login_as(create(:user))

    visit new_debate_path

    expect(page).to have_field "Tags"
    expect(find_field("Tags")["aria-describedby"]).to eq "debate_tag_list_help_text"
    expect(find("#debate_tag_list", visible: :all)["aria-hidden"]).to eq "true"
  end

  scenario "Keeps edited tags when moving back and forward" do
    debate = create(:debate, tag_list: "Economy")

    login_as(debate.author)
    visit edit_debate_path(debate)
    remove_tag_list_tag "Economy"
    fill_in_tag_list "Taxes"
    click_link "View debate"

    expect(page).to have_css "h1", exact_text: debate.title

    go_back

    expect(page).to have_css ".taggable-fields .ts-wrapper", count: 1
    expect(find_field("Tags")["aria-labelledby"]).to eq find("label", exact_text: "Tags")[:id]
    expect(page).to have_css ".taggable-fields .item", count: 1
    expect(page).to have_css ".item[data-value='Taxes']"
    expect(page).not_to have_css ".item[data-value='Economy']"

    go_forward

    expect(page).to have_css "h1", exact_text: debate.title

    go_back

    expect(page).to have_css ".taggable-fields .ts-wrapper", count: 1
    expect(page).to have_css ".taggable-fields .item", count: 1
    expect(page).to have_css ".item[data-value='Taxes']"
    expect(page).not_to have_css ".item[data-value='Economy']"

    fill_in_tag_list "Schools"
    click_button "Save changes"

    expect(page).to have_content "Debate updated successfully."

    within(".tags") do
      expect(page).to have_link "Taxes"
      expect(page).to have_link "Schools"
      expect(page).not_to have_link "Economy"
    end
  end

  scenario "Update" do
    create(:tag, :category, name: "Education")
    create(:tag, :category, name: "Health")
    debate = create(:debate, tag_list: "Economy, Education")

    login_as(debate.author)
    visit edit_debate_path(debate)

    expect(page).to have_css ".taggable-fields .item[data-value='Economy']"
    expect(page).to have_checked_field "Education"
    expect(page).to have_unchecked_field "Health"

    find("label", exact_text: "Education").click
    find("label", exact_text: "Health").click
    fill_in_tag_list "Taxes"
    click_button "Save changes"

    expect(page).to have_content "Debate updated successfully."

    within(".tags") do
      expect(page).to have_link "Economy"
      expect(page).to have_link "Taxes"
      expect(page).to have_link "Health"
      expect(page).not_to have_link "Education"
    end
  end

  scenario "Delete" do
    debate = create(:debate, tag_list: "Economía")

    login_as(debate.author)
    visit edit_debate_path(debate)

    clear_tag_list
    click_button "Save changes"

    expect(page).to have_content "Debate updated successfully."
    expect(page).not_to have_content "Economía"
  end

  scenario "Category checkbox stays in sync with the tags field" do
    create(:tag, :category, name: "Education")
    create(:tag, :category, name: "Health")

    login_as(create(:user))
    visit new_debate_path

    fill_in_tag_list "Education"

    expect(page).to have_checked_field "Education"
    expect(page).to have_unchecked_field "Health"

    remove_tag_list_tag "Education"

    expect(page).to have_unchecked_field "Education"
  end

  scenario "Select a category tag with the Enter key without submitting" do
    create(:tag, :category, name: "Education")

    login_as(create(:user))
    visit new_debate_path

    find_field("Education", visible: :all).send_keys :enter

    expect(page).to have_css ".item[data-value='Education']"
    expect(page).not_to have_content "errors prevented"
  end

  context "Tag cloud" do
    scenario "Proposals" do
      create(:proposal, tag_list: "Medio Ambiente")
      create(:proposal, tag_list: "Economía")

      visit proposals_path

      within "#tag-cloud" do
        expect(page).to have_content "Medio Ambiente"
        expect(page).to have_content "Economía"
      end
    end

    scenario "Debates" do
      create(:debate, tag_list: "Medio Ambiente")
      create(:debate, tag_list: "Economía")

      visit debates_path

      within "#tag-cloud" do
        expect(page).to have_content "Medio Ambiente"
        expect(page).to have_content "Economía"
      end
    end

    scenario "scoped by category" do
      create(:tag, :category, name: "Medio Ambiente")
      create(:tag, :category, name: "Economía")

      create(:proposal, tag_list: "Medio Ambiente, Agua")
      create(:proposal, tag_list: "Economía, Corrupción")

      visit proposals_path(search: "Economía")

      within "#tag-cloud" do
        expect(page).to have_css(".tag", count: 1)
        expect(page).to have_content "Corrupción"
        expect(page).not_to have_content "Economía"
      end
    end

    scenario "scoped by district" do
      create(:geozone, name: "Madrid")
      create(:geozone, name: "Barcelona")

      create(:proposal, tag_list: "Madrid, Agua")
      create(:proposal, tag_list: "Barcelona, Playa")

      visit proposals_path(search: "Barcelona")

      within "#tag-cloud" do
        expect(page).to have_css(".tag", count: 1)
        expect(page).to have_content "Playa"
        expect(page).not_to have_content "Agua"
      end
    end

    scenario "tag links" do
      proposal1 = create(:proposal, tag_list: "Medio Ambiente")
      proposal2 = create(:proposal, tag_list: "Medio Ambiente")
      proposal3 = create(:proposal, tag_list: "Economía")

      visit proposals_path

      within "#tag-cloud" do
        click_link "Medio Ambiente"
      end

      expect(page).to have_css ".proposal", count: 2
      expect(page).to have_content proposal1.title
      expect(page).to have_content proposal2.title
      expect(page).not_to have_content proposal3.title
    end
  end
end
