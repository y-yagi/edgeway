module Edgeway
  # The parts of require "time" that Edgeway uses. Requiring it compiles the
  # whole date library into the wasm.
  #
  # The parsers take the forms Time.httpdate and Time.iso8601 do, but keep
  # fractions of a second to the microsecond only.
  module TimeFormat
    MONTH_NAMES = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
    MINUTES_PER_DAY = 1440

    IMF_FIXDATE = /\A\s*(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun), (\d\d) (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (\d{4}) (\d\d):(\d\d):(\d\d) GMT\s*\z/i
    RFC850_DATE = /\A\s*(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday), (\d\d)-(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)-(\d\d) (\d\d):(\d\d):(\d\d) GMT\s*\z/i
    ASCTIME_DATE = /\A\s*(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun) (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) (\d\d| \d) (\d\d):(\d\d):(\d\d) (\d{4})\s*\z/i
    ISO8601_TIME = /\A\s*(-?\d+)-(\d\d)-(\d\d)T(\d\d):(\d\d):(\d\d)(?:\.(\d+))?(Z|[+-]\d\d(?::?\d\d)?)?\s*\z/i

    def self.http_date(time)
      time.getutc.strftime("%a, %d %b %Y %H:%M:%S GMT")
    end

    def self.iso8601(time)
      time.getutc.strftime("%Y-%m-%dT%H:%M:%S.%LZ")
    end

    def self.parse_http_date(text)
      parse_imf_fixdate(text) || parse_rfc850_date(text) || parse_asctime_date(text)
    rescue ArgumentError
      nil
    end

    def self.parse_imf_fixdate(text)
      match = IMF_FIXDATE.match(text)
      return nil if match.nil?
      utc_time([match[3].to_i, month_number(match[2]), match[1].to_i, match[4].to_i, match[5].to_i, match[6].to_i], 0)
    end

    def self.parse_rfc850_date(text)
      match = RFC850_DATE.match(text)
      return nil if match.nil?
      year = match[3].to_i
      year += year < 50 ? 2000 : 1900
      utc_time([year, month_number(match[2]), match[1].to_i, match[4].to_i, match[5].to_i, match[6].to_i], 0)
    end

    def self.parse_asctime_date(text)
      match = ASCTIME_DATE.match(text)
      return nil if match.nil?
      utc_time([match[6].to_i, month_number(match[1]), match[2].to_i, match[3].to_i, match[4].to_i, match[5].to_i], 0)
    end

    def self.parse_iso8601(text)
      match = ISO8601_TIME.match(text)
      return nil if match.nil?
      fields = [match[1].to_i, match[2].to_i, match[3].to_i, match[4].to_i, match[5].to_i, match[6].to_i]
      microseconds = microseconds_for(match[7].to_s)
      zone = match[8]
      return local_time(fields, microseconds) if zone.nil?
      offset = offset_minutes(zone)
      return nil if offset.abs >= MINUTES_PER_DAY
      time = utc_time(fields, microseconds)
      time.nil? ? nil : time - offset * 60
    rescue ArgumentError, RangeError
      nil
    end

    def self.month_number(name)
      MONTH_NAMES.index(name.upcase).to_i + 1
    end

    def self.microseconds_for(fraction)
      "#{fraction}000000"[0, 6].to_i
    end

    def self.offset_minutes(zone)
      return 0 if zone.length == 1
      digits = zone[1, zone.length - 1].delete(":")
      minutes = digits[0, 2].to_i * 60 + digits[2, 2].to_s.to_i
      zone.start_with?("-") ? -minutes : minutes
    end

    # fields is [year, month, day, hour, minute, second], in
    # the ranges Time.utc takes; a day past the end of its month rolls over.
    def self.valid_fields?(fields)
      _year, month, day, hour, minute, second = fields
      return false if month < 1 || month > 12 || day < 1 || day > 31
      return false if hour > 24 || minute > 59 || second > 60
      hour < 24 || (minute == 0 && second == 0)
    end

    def self.utc_time(fields, microseconds)
      return nil unless valid_fields?(fields)
      year, month, day, hour, minute, second = fields
      Time.utc(year, month, day, hour, minute, second, microseconds)
    end

    def self.local_time(fields, microseconds)
      return nil unless valid_fields?(fields)
      year, month, day, hour, minute, second = fields
      Time.local(year, month, day, hour, minute, second, microseconds).utc
    end
  end
end
