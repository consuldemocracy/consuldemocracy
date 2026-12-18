# AI Proposal Feedback

## Overview

The AI Proposal Feedback feature lets users get feedback on a proposal before submitting it. While creating or editing a proposal, users can click a button to have a Large Language Model (LLM) evaluate the title, summary and text of their draft against a list of criteria defined by administrators.

For each criterion, the feedback says whether it's met, partially met or not met, and what could be improved. The LLM never rewrites the proposal; users decide what to change.

## Configuration

### Step 1: Configure the LLM

Configure an LLM provider and model as described in the [User content translations](user_content_translations.md) documentation.

### Step 2: Enable the feature

1. Navigate to **Admin > Global Settings > LLM Settings**
2. Enable the **AI Proposal Feedback** feature toggle
3. Optionally, edit the **Proposal Feedback Criteria**

The feature can only be enabled when an LLM provider and model are selected.

### Step 3: Define the criteria (optional)

The criteria are a plain text list where each line contains a short title, a colon and an explanation. For example:

```text
- Title is brief and descriptive: it can be understood without reading the rest of the proposal.
- Nothing is written in capital letters: neither the title nor whole sentences.
```

The LLM evaluates the criteria in the given order, and the feedback is written in the language the user is browsing the site in.

### Step 4: Customize the prompt (optional)

The prompt is defined as `proposal_feedback_prompt` in `config/llm_prompts.yml`. It uses the `%{criteria}`, `%{proposal}` and `%{output_locale}` placeholders.

The parts of the prompt that never change come first and the proposal comes last, so providers that support prompt caching can reuse the beginning of the prompt between requests. Keep this order when customizing it.

## How it works

1. The user fills in the title, summary and/or text of the proposal and clicks **Get feedback**
2. The form data is sent to `ProposalFeedbackController#create`, which extracts the translation being edited, or the first one with content
3. `ProposalFeedback::Llm::Client` sends the fields and the criteria to the LLM
4. The feedback is rendered as a list below the form fields; links, images and HTML in the LLM response are ignored
5. The user can edit the proposal and click **Refresh feedback** to evaluate it again

The feedback isn't stored; nothing is sent to the LLM until the user clicks the button.

The feature isn't available in the management section, since managers create proposals on behalf of other users.

## Rate limiting

To prevent abuse and unexpected costs, each user can request feedback 10 times every 15 minutes, and each field sent to the LLM is limited to 6,000 characters.

## Pricing considerations

Each request sends the prompt, the criteria and the proposal fields, and receives one short sentence per criterion. With the default criteria, a typical request uses between 500 and 1,500 input tokens and between 100 and 300 output tokens.
