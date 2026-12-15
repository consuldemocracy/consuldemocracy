module OpenapiContract
  def self.definition
    @definition ||= OpenapiFirst.load(Rails.root.join("doc/openapi.yaml").to_s)
  end

  def assert_openapi_conform(status:)
    rack_request = request
    if response.status != status
      raise OpenapiFirst::Error,
            "Expected status #{status}, but got #{response.status} " \
            "from #{rack_request.request_method} #{rack_request.fullpath}."
    end

    rack_request.body.rewind if rack_request.body.respond_to?(:rewind)

    definition = OpenapiContract.definition
    definition.validate_request(rack_request, raise_error: true)
    definition.validate_response(rack_request, response, raise_error: true)
  end
end
