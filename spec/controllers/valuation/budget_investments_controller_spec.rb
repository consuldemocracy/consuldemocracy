require "rails_helper"

describe Valuation::BudgetInvestmentsController do
  let(:valuator) { create(:valuator) }
  let(:budget) { create(:budget, valuators: [valuator]) }
  before { sign_in(valuator.user) }

  describe "GET index" do
    it "raises an exception when the feature is disabled" do
      Setting["process.budgets"] = false

      expect do
        get :index, params: { budget_id: budget.id }
      end.to raise_exception(FeatureFlags::FeatureDisabled)
    end

    it "raises an error if budget slug is not found" do
      expect do
        get :index, params: { budget_id: "wrong_budget" }
      end.to raise_error ActiveRecord::RecordNotFound
    end

    it "raises an error if budget id is not found" do
      expect do
        get :index, params: { budget_id: 0 }
      end.to raise_error ActiveRecord::RecordNotFound
    end
  end

  describe "GET show" do
    it "is not visible for not assigned valuators" do
      investment = create(:budget_investment, budget: budget)
      login_as create(:valuator).user

      expect do
        get :show, params: { budget_id: budget.id, id: investment.id }
      end.to raise_error ActionController::RoutingError
    end

    it "is visible for valuators assigned via a valuator group" do
      valuator_group = create(:valuator_group, valuators: [valuator])
      investment = create(:budget_investment, budget: budget, valuator_groups: [valuator_group])

      get :show, params: { budget_id: budget.id, id: investment.id }

      expect(response).to have_http_status(:ok)
    end

    it "is not visible for valuators belonging to a different valuator group" do
      other_group = create(:valuator_group)
      create(:valuator_group, valuators: [valuator])
      investment = create(:budget_investment, budget: budget, valuator_groups: [other_group])

      expect do
        get :show, params: { budget_id: budget.id, id: investment.id }
      end.to raise_error ActionController::RoutingError
    end
  end

  describe "GET edit" do
    let(:budget) { create(:budget, :valuating) }

    it "is accessible for valuators assigned via a valuator group" do
      valuator_group = create(:valuator_group, valuators: [valuator])
      investment = create(:budget_investment, budget: budget, valuator_groups: [valuator_group])

      get :edit, params: { budget_id: budget.id, id: investment.id }

      expect(response).to have_http_status(:ok)
    end

    it "raises an error for valuators not assigned individually or via a group" do
      other_group = create(:valuator_group)
      create(:valuator_group, valuators: [valuator])
      investment = create(:budget_investment, budget: budget, valuator_groups: [other_group])

      expect do
        get :edit, params: { budget_id: budget.id, id: investment.id }
      end.to raise_error ActionController::RoutingError
    end
  end

  describe "PATCH valuate" do
    let(:budget) { create(:budget, :valuating) }

    it "allows valuators assigned via a valuator group to update the dossier" do
      valuator_group = create(:valuator_group, valuators: [valuator])
      investment = create(:budget_investment, budget: budget, valuator_groups: [valuator_group])

      patch :valuate, params: {
        budget_id: budget.id,
        id: investment.id,
        budget_investment: { feasibility: "feasible", price: "1000" }
      }

      expect(response).to redirect_to(valuation_budget_budget_investment_path(budget, investment))
      expect(investment.reload.feasibility).to eq("feasible")
      expect(investment.price).to eq(1000)
    end

    it "raises an error for valuators not assigned individually or via a group" do
      other_group = create(:valuator_group)
      create(:valuator_group, valuators: [valuator])
      investment = create(:budget_investment, budget: budget, valuator_groups: [other_group])

      expect do
        patch :valuate, params: {
          budget_id: budget.id,
          id: investment.id,
          budget_investment: { feasibility: "feasible", price: "1000" }
        }
      end.to raise_error ActionController::RoutingError
    end
  end
end
