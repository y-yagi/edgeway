require_relative "client"

module Edgeway
  module HTTP
    class UnstubbedRequest < Edgeway::Error; end

    class StubTransport < Transport
      attr_reader :requests

      def initialize
        @answers = {}
        @body_sizes = {}
        @requests = []
      end

      def stub(verb, url, status, body, headers)
        lowered = {}
        headers.each { |name, value| lowered[name.to_s.downcase] = value.to_s }
        @answers[key(verb, url)] = JSON.generate({ "status" => status, "headers" => lowered, "body_base64" => [body].pack("m0") })
        @body_sizes[key(verb, url)] = body.bytesize
      end

      def stub_error(verb, url, message, timeout)
        answer = { "error" => message }
        answer["timeout"] = true if timeout
        @answers[key(verb, url)] = JSON.generate(answer)
        @body_sizes[key(verb, url)] = 0
      end

      def request(payload)
        sent = JSON.parse(payload)
        @requests << sent
        request_key = key(sent["method"], sent["url"])
        answer = @answers[request_key] || raise(UnstubbedRequest, "no stub for #{sent["method"]} #{sent["url"]} (add stub_http to the test)")
        return JSON.generate({ "error" => "response is too large" }) if @body_sizes[request_key] > sent["max_bytes"].to_i

        answer
      end

      private

      def key(verb, url) = "#{verb.to_s.upcase} #{url}"
    end
  end
end
