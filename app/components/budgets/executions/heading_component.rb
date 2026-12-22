class Budgets::Executions::HeadingComponent < ApplicationComponent
  attr_reader :heading, :investments, :total

  def initialize(heading, investments, total:)
    @heading = heading
    @investments = investments
    @total = total
  end
end
