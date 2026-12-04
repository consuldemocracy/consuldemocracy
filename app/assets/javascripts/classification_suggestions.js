(function() {
  "use strict";

  var CS;

  CS = App.ClassificationSuggestions = {
    panelSelector: ".classification-suggestions-tags, .classification-suggestions-sdgs",
    appliedClasses: "is-applied hide",
    remainingSelector: ".classification-suggestion:not(.is-applied)",
    fingerprintKey: "classification-suggestions-fingerprint",
    fullKey: "classification-suggestions-full",
    listSelectors: {
      tags: ".taggable-fields input.tomselected",
      sdgs: ".sdg-related-list-selector .input"
    },
    // Only draft content (title, summary, description and translation
    // locales being destroyed) invalidates cached suggestions. Tags and SDGs
    // are excluded so that manual list edits don't trigger a new request.
    draftFieldPattern: new RegExp(
      "^[^\\[]+(\\[translations_attributes\\]\\[[^\\]]+\\])?" +
      "\\[(title|summary|description|_destroy)\\]$"
    ),

    initialize: function() {
      $("body").on("click", ".suggest-classification", function() {
        CS.requestSuggestions($(this));
      });

      $("body").on("click", ".classification-suggestion", function() {
        CS.applySuggestion($(this));
      });

      $("body").on("click", ".classification-accept-all", function() {
        var $panel = $(this).closest(CS.panelSelector);

        CS.remainingSuggestions($panel).each(function() {
          if (CS.applySuggestion($(this)) === false) {
            return false;
          }
        });
      });

      $("body").on("click", ".classification-dismiss", function() {
        CS.dismissPanel($(this).closest(CS.panelSelector));
      });

      // Turbolinks restores cached pages from a cloned DOM, which drops the
      // Tom Select controls' listeners. Re-bind any panels already on the page.
      $(CS.panelSelector).closest("form").each(function() {
        CS.bindListSync($(this));
      });
    },
    panelsFor: function($form) {
      return {
        tags: $form.find(".classification-suggestions-tags"),
        sdgs: $form.find(".classification-suggestions-sdgs")
      };
    },
    syncEditors: function() {
      if (typeof CKEDITOR === "undefined") {
        return;
      }

      for (var name in CKEDITOR.instances) {
        if (Object.prototype.hasOwnProperty.call(CKEDITOR.instances, name)) {
          CKEDITOR.instances[name].updateElement();
        }
      }
    },
    draftFingerprint: function($form) {
      var draft = $form.serializeArray().filter(function(item) {
        return CS.draftFieldPattern.test(item.name);
      });

      return JSON.stringify(draft);
    },
    requestSuggestions: function($button) {
      var $form = $button.closest("form");
      var resourceType = $button.data("resource-type");
      var panels = CS.panelsFor($form);
      var fingerprint;
      var params;

      CS.syncEditors();
      fingerprint = CS.draftFingerprint($form);

      if (CS.restorePanelsIfCached($form, panels, fingerprint)) {
        return;
      }

      // Cleared first so a failed or interrupted request never leaves a stale cache.
      $form.removeData(CS.fingerprintKey);
      $form.removeData(CS.fullKey);

      $button.prop("disabled", true);
      $button.addClass("is-loading");
      CS.showPanelState(panels.tags, "loading");
      CS.showPanelState(panels.sdgs, "loading");

      params = $form.serializeArray().filter(function(item) {
        return item.name !== "_method";
      });
      params.push({ name: "resource_type", value: resourceType });

      $.ajax({
        url: "/classification_suggestions",
        type: "POST",
        data: $.param(params),
        dataType: "json",
        timeout: 50000,
        success: function(data) {
          CS.renderResponse($form, data, fingerprint);
        },
        error: function() {
          CS.showPanelState(panels.tags, "network-error");
          CS.showPanelState(panels.sdgs, "network-error");
        },
        complete: function() {
          $button.prop("disabled", false);
          $button.removeClass("is-loading");
        }
      });
    },
    showPanelState: function($panel, state) {
      if (!$panel.length) {
        return;
      }

      // Asking for suggestions is an explicit request, so it reopens a dismissed panel.
      $panel.data("dismissed", false);
      $panel.removeClass("hide").removeAttr("aria-labelledby");
      if (state === "loading") {
        $panel.find(".classification-suggestions-body").empty();
      }
      $panel
        .find([
          ".classification-suggestions-body",
          ".classification-suggestions-loading",
          ".classification-suggestions-network-error"
        ].join(", "))
        .addClass("hide");
      $panel.find(".classification-suggestions-" + state).removeClass("hide");
    },
    renderResponse: function($form, data, fingerprint) {
      var panels = CS.panelsFor($form);

      if (panels.tags.length && data.tags) {
        panels.tags.replaceWith(data.tags);
      }

      if (panels.sdgs.length && data.sdgs) {
        panels.sdgs.replaceWith(data.sdgs);
      }

      panels = CS.panelsFor($form);
      $form.data(CS.fullKey, {
        tags: CS.panelIsFull(panels.tags),
        sdgs: CS.panelIsFull(panels.sdgs)
      });

      if (CS.hasErrorCallout($form)) {
        $form.removeData(CS.fingerprintKey);
      } else {
        $form.data(CS.fingerprintKey, fingerprint);
      }

      CS.bindListSync($form);
    },
    hasErrorCallout: function($form) {
      var $errors = $form.find(
        ".classification-suggestions-body .classification-suggestions-message.alert"
      );

      return $errors.length > 0;
    },
    // Explicit dismissal (close button). The panel stays closed until the user
    // asks for suggestions again.
    dismissPanel: function($panel) {
      if (!$panel.length) {
        return;
      }

      $panel.data("dismissed", true);
      $panel.addClass("hide");
    },
    // Automatic hiding when no suggestions remain. Not a dismissal, so the
    // panel can reappear when a suggested tag is removed again.
    hidePanel: function($panel) {
      $panel.addClass("hide");
    },
    revealPanel: function($panel) {
      $panel.data("dismissed", false);
      $panel.removeClass("hide");
    },
    remainingSuggestions: function($panel) {
      return $panel.find(CS.remainingSelector);
    },
    panelHasSuggestions: function($panel) {
      return $panel.length > 0 && CS.remainingSuggestions($panel).length > 0;
    },
    listLimit: function($panel) {
      return parseInt($panel.data("tag-list-limit") || $panel.data("sdg-list-limit"), 10) || 6;
    },
    panelIsFull: function($panel) {
      return $panel.data("list-full") === true;
    },
    listWasFull: function($panel, key) {
      var full = $panel.closest("form").data(CS.fullKey) || {};

      return !!full[key];
    },
    listControl: function($form, key) {
      var input = $form.find(CS.listSelectors[key])[0];

      return input && input.tomselect;
    },
    listAtCapacity: function($form, key, $panel) {
      var control = CS.listControl($form, key);

      return !!(control && control.items.length >= CS.listLimit($panel));
    },
    fullListHasRoom: function($form, panels) {
      var full = $form.data(CS.fullKey) || {};

      return ["tags", "sdgs"].some(function(key) {
        return full[key] && !CS.listAtCapacity($form, key, panels[key]);
      });
    },
    canAddTag: function($form, $panel) {
      var control = CS.listControl($form, "tags");

      return !!(control && control.items.length < CS.listLimit($panel));
    },
    showPanelNotice: function($panel) {
      $panel.find(".classification-suggestions-notice").removeClass("hide");
    },
    clearPanelNotice: function($panel) {
      $panel.find(".classification-suggestions-notice").addClass("hide");
    },
    normalizeValue: function(value) {
      return String(value).toLowerCase();
    },
    bindListSync: function($form) {
      ["tags", "sdgs"].forEach(function(key) {
        var control = CS.listControl($form, key);
        var $panel = CS.panelsFor($form)[key];

        if (!control || !$panel.length) {
          return;
        }

        if (!control.classificationSuggestionsBound) {
          control.classificationSuggestionsBound = true;
          control.on("change", function() {
            CS.syncPanelToControl(CS.panelsFor($form)[key], control, key);
          });
        }

        CS.syncPanelToControl($panel, control, key);
      });
    },
    syncPanelToControl: function($panel, control, key) {
      var selected;

      if (!$panel.length || !control) {
        return;
      }

      var listHasRoom = control.items.length < CS.listLimit($panel);

      if (CS.listWasFull($panel, key) && listHasRoom && !$panel.hasClass("hide")) {
        CS.hidePanel($panel);
        return;
      }

      if ($panel.find(".classification-suggestion").length === 0) {
        return;
      }

      selected = control.items.map(CS.normalizeValue);

      $panel.find(".classification-suggestion").each(function() {
        var $button = $(this);
        var value = CS.normalizeValue($button.attr("data-value"));
        var selectedNow = selected.indexOf(value) !== -1;

        $button.toggleClass(CS.appliedClasses, selectedNow);
      });

      if (control.items.length < CS.listLimit($panel)) {
        CS.clearPanelNotice($panel);
      }

      if (CS.remainingSuggestions($panel).length === 0) {
        CS.hidePanel($panel);
      } else if (!$panel.data("dismissed")) {
        $panel.removeClass("hide");
      }
    },
    restorePanelsIfCached: function($form, panels, fingerprint) {
      var tagsCached = CS.panelHasSuggestions(panels.tags);
      var sdgsCached = CS.panelHasSuggestions(panels.sdgs);

      if (!tagsCached && !sdgsCached) {
        return false;
      }

      if ($form.data(CS.fingerprintKey) !== fingerprint) {
        return false;
      }

      if (CS.fullListHasRoom($form, panels)) {
        return false;
      }

      if (tagsCached) {
        CS.revealPanel(panels.tags);
      }

      if (sdgsCached) {
        CS.revealPanel(panels.sdgs);
      }

      return true;
    },
    applySuggestion: function($button) {
      var type = $button.data("suggestion-type");
      var value = $button.attr("data-value");
      var $form = $button.closest("form");
      var $panel = $button.closest(CS.panelSelector);

      if ($button.hasClass("is-applied")) {
        return true;
      }

      if ((type === "category" || type === "tag") && !CS.canAddTag($form, $panel)) {
        CS.showPanelNotice($panel);
        return false;
      }

      if (type === "category") {
        CS.applyCategory($form, value);
      } else if (type === "tag") {
        CS.applyTag($form, value);
      } else if (type === "sdg") {
        CS.applySdg($form, value);
      }

      return true;
    },
    applyCategory: function($form, value) {
      var target = CS.normalizeValue(value);
      var $checkbox = $form.find(".taggable-fields .tags input[type='checkbox']").filter(function() {
        return CS.normalizeValue($(this).attr("data-list-value")) === target;
      });

      if ($checkbox.length) {
        if (!$checkbox.prop("checked")) {
          $checkbox.prop("checked", true).trigger("change");
        }
        return;
      }

      CS.applyTag($form, value);
    },
    applyTag: function($form, value) {
      CS.addListValue($form, "tags", value);
    },
    applySdg: function($form, value) {
      CS.addListValue($form, "sdgs", value);
    },
    addListValue: function($form, key, value) {
      var control = CS.listControl($form, key);
      var target;
      var alreadySelected;

      if (!control) {
        return;
      }

      target = CS.normalizeValue(value);
      alreadySelected = control.items.some(function(item) {
        return CS.normalizeValue(item) === target;
      });

      if (!alreadySelected) {
        control.createItem(value);
      }
    }
  };
}).call(this);
