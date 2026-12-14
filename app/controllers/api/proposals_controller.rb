class Api::ProposalsController < ProposalsController
  include Api::Base

  def show
  end

  def vote
    return super unless @proposal.archived?

    @proposal.errors.add(:base, t("proposals.proposal.archived"))
    respond_with @proposal
  end

  private

    def load_featured
    end
end
