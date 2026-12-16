(function() {
  "use strict";
  App.ProposalsFeedback = {
    showError: function(box) {
      var error = $("<small class='error'></small>").text(box.data("error-message"));
      box.find(".proposal-feedback-results").html(error);
    },
    initialize: function() {
      $("body").on("click", ".js-proposal-feedback", function() {
        var form, button, box;
        button = $(this);
        form = button.closest("form");
        box = button.closest(".proposal-feedback");

        button.prop("disabled", true);
        button.addClass("is-loading");
        box.find(".proposal-feedback-results").empty();

        $.ajax({
          url: box.data("url"),
          type: "POST",
          data: App.DraftForm.serialize(form, box.data("resource-type")),
          dataType: "text",
          success: function(script) {
            $.globalEval(script);
          },
          error: function() {
            App.ProposalsFeedback.showError(box);
            button.prop("disabled", false);
            button.removeClass("is-loading");
          }
        });
      });
    }
  };
}).call(this);
