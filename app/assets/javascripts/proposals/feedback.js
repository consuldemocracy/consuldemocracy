(function() {
  "use strict";
  App.ProposalsFeedback = {
    showProgress: function(box) {
      var progress = $("<p class='proposal-feedback-progress'></p>").text(box.data("progress-message"));
      box.find(".proposal-feedback-results").html(progress);
    },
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
        App.ProposalsFeedback.showProgress(box);

        $.ajax({
          url: box.data("url"),
          type: "POST",
          data: App.DraftForm.serialize(form, box.data("resource-type")) + "&" +
                $.param({ translation_locale: App.Globalize.selected_language() }),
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
