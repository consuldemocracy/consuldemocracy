(function() {
  "use strict";
  App.DraftForm = {
    draftFieldPattern: new RegExp(
      "^[^\\[]+(\\[translations_attributes\\]\\[[^\\]]+\\])?" +
      "\\[(title|summary|description|_destroy)\\]$"
    ),
    syncEditors: function() {
      if (typeof CKEDITOR === "undefined") {
        return;
      }

      for (var name in CKEDITOR.instances) {
        CKEDITOR.instances[name].updateElement();
      }
    },
    fingerprint: function($form) {
      var draft;

      App.DraftForm.syncEditors();
      draft = $form.serializeArray().filter(function(item) {
        return App.DraftForm.draftFieldPattern.test(item.name);
      });

      return JSON.stringify(draft);
    },
    serialize: function($form, resourceType) {
      var params;

      App.DraftForm.syncEditors();
      params = $form.serializeArray().filter(function(item) {
        return item.name !== "_method";
      });
      params.push({ name: "resource_type", value: resourceType });

      return $.param(params);
    }
  };
}).call(this);
