(function() {
  "use strict";

  var draftFieldPattern = new RegExp(
    "^[^\\[]+(\\[translations_attributes\\]\\[[^\\]]+\\])?" +
    "\\[(title|summary|description|_destroy)\\]$"
  );

  function syncEditors() {
    if (typeof CKEDITOR === "undefined") {
      return;
    }

    for (var name in CKEDITOR.instances) {
      if (Object.prototype.hasOwnProperty.call(CKEDITOR.instances, name)) {
        CKEDITOR.instances[name].updateElement();
      }
    }
  }

  App.DraftForm = {
    fingerprint: function($form) {
      var draft;

      syncEditors();
      draft = $form.serializeArray().filter(function(item) {
        return draftFieldPattern.test(item.name);
      });

      return JSON.stringify(draft);
    },
    serialize: function($form, resourceType) {
      var params;

      syncEditors();
      params = $form.serializeArray().filter(function(item) {
        return item.name !== "_method";
      });
      params.push({ name: "resource_type", value: resourceType });

      return $.param(params);
    }
  };
}).call(this);
