module Edgeway
  module HTTP
    DEFAULT_TIMEOUT = 10
    MAX_TIMEOUT = 300
    DEFAULT_MAX_BYTES = 1024 * 1024
    MAX_BYTES_LIMIT = 8 * 1024 * 1024

    class ClientResponse
      attr_reader :status, :headers, :body

      def initialize(status, headers, body)
        @status = status
        @headers = headers
        @body = body
      end

      def success? = @status >= 200 && @status < 300

      def json = JSON.parse(@body)
    end

    class Transport
      def request(payload)
        JSON.generate({ "error" => "no HTTP transport is set" })
      end
    end

    @client = Transport.new

    def self.client = @client

    def self.client=(client)
      @client = client
    end

    def self.get(url, headers: {}, timeout: DEFAULT_TIMEOUT, max_bytes: DEFAULT_MAX_BYTES)
      send_request("GET", url, "", headers, timeout, max_bytes)
    end

    def self.delete(url, headers: {}, timeout: DEFAULT_TIMEOUT, max_bytes: DEFAULT_MAX_BYTES)
      send_request("DELETE", url, "", headers, timeout, max_bytes)
    end

    def self.post(url, body: "", headers: {}, timeout: DEFAULT_TIMEOUT, max_bytes: DEFAULT_MAX_BYTES)
      send_request("POST", url, body, headers, timeout, max_bytes)
    end

    def self.put(url, body: "", headers: {}, timeout: DEFAULT_TIMEOUT, max_bytes: DEFAULT_MAX_BYTES)
      send_request("PUT", url, body, headers, timeout, max_bytes)
    end

    def self.patch(url, body: "", headers: {}, timeout: DEFAULT_TIMEOUT, max_bytes: DEFAULT_MAX_BYTES)
      send_request("PATCH", url, body, headers, timeout, max_bytes)
    end

    def self.send_request(verb, url, body, headers, timeout, max_bytes)
      timeout_ms = timeout_milliseconds(timeout)
      byte_limit = checked_max_bytes(max_bytes)
      payload = JSON.generate({
        "method" => verb, "url" => url, "headers" => headers, "body" => body,
        "timeout_ms" => timeout_ms, "max_bytes" => byte_limit
      })
      parse_answer(client.request(payload))
    end

    def self.timeout_milliseconds(timeout)
      milliseconds = timeout > MAX_TIMEOUT ? 0 : (timeout * 1000).to_i
      raise ArgumentError, "timeout must be 0.001 to #{MAX_TIMEOUT} seconds" if milliseconds < 1

      milliseconds
    end

    def self.checked_max_bytes(max_bytes)
      return max_bytes if max_bytes.is_a?(Integer) && max_bytes >= 1 && max_bytes <= MAX_BYTES_LIMIT

      raise ArgumentError, "max_bytes must be an Integer from 1 to #{MAX_BYTES_LIMIT}"
    end

    def self.parse_answer(text)
      answer = JSON.parse(text)
      raise Timeout, answer["error"] if answer.key?("timeout")
      raise Error, answer["error"] if answer.key?("error")

      body = answer["body_base64"].unpack1("m0")
      body.force_encoding("UTF-8")
      ClientResponse.new(answer["status"], answer["headers"], body)
    end
  end
end
