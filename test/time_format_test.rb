require_relative "test_helper"

class TimeFormatTest < SpinelTest::Unit::TestCase
  NOON = "2026-11-01T09:05:03.000Z"

  def format(time)
    time.nil? ? nil : Edgeway::TimeFormat.iso8601(time)
  end

  def http(text)
    format(Edgeway::TimeFormat.parse_http_date(text))
  end

  def iso(text)
    format(Edgeway::TimeFormat.parse_iso8601(text))
  end

  def test_http_date_is_in_utc
    time = Time.new(2026, 11, 1, 18, 5, 3, "+09:00")
    assert_equal "Sun, 01 Nov 2026 09:05:03 GMT", Edgeway::TimeFormat.http_date(time)
    assert_equal 18, time.hour
  end

  def test_iso8601_is_in_utc_with_milliseconds
    time = Time.new(2026, 11, 1, 18, 5, 3, "+09:00")
    assert_equal NOON, Edgeway::TimeFormat.iso8601(time)
    assert_equal 18, time.hour
  end

  def test_iso8601_truncates_the_fraction
    time = Time.utc(2026, 1, 2, 3, 4, 5, 999999)
    assert_equal "2026-01-02T03:04:05.999Z", Edgeway::TimeFormat.iso8601(time)
  end

  def test_parses_the_three_http_date_forms
    assert_equal NOON, http("Sun, 01 Nov 2026 09:05:03 GMT")
    assert_equal NOON, http("Sunday, 01-Nov-26 09:05:03 GMT")
    assert_equal NOON, http("Sun Nov  1 09:05:03 2026")
    assert_equal NOON, http("  sun, 01 nov 2026 09:05:03 gmt ")
  end

  def test_parses_every_month_name
    names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    months = names.map { |name| http("Thu, 01 #{name} 2026 00:00:00 GMT").to_s[5, 2] }
    assert_equal ["01", "02", "03", "04", "05", "06", "07", "08", "09", "10", "11", "12"], months
  end

  def test_second_60_is_the_next_minute
    assert_equal "2017-01-01T00:00:00.000Z", http("Sat, 31 Dec 2016 23:59:60 GMT")
    assert_equal "2017-01-01T00:00:00.000Z", iso("2016-12-31T23:59:60Z")
  end

  def test_refuses_invalid_utf8
    assert_nil http("Sun, 01 Nov 2026 09:05:03 GMT\xFF")
    assert_nil iso("2026-11-01T09:05:03Z\xFF")
  end

  def test_a_two_digit_year_from_50_is_in_the_last_century
    assert_equal "2049-11-01T09:05:03.000Z", http("Monday, 01-Nov-49 09:05:03 GMT")
    assert_equal "1950-11-01T09:05:03.000Z", http("Wednesday, 01-Nov-50 09:05:03 GMT")
  end

  def test_an_http_date_past_the_end_of_its_month_rolls_over
    assert_equal "2026-03-03T00:00:00.000Z", http("Tue, 31 Feb 2026 00:00:00 GMT")
    assert_equal "2026-11-02T00:00:00.000Z", http("Sun, 01 Nov 2026 24:00:00 GMT")
  end

  def test_refuses_what_is_not_an_http_date
    assert_nil http("garbage")
    assert_nil http("")
    assert_nil http("Sun, 32 Nov 2026 09:05:03 GMT")
    assert_nil http("Sun, 00 Nov 2026 09:05:03 GMT")
    assert_nil http("Sun, 01 Nov 2026 24:00:01 GMT")
    assert_nil http("Sun, 01 Nov 2026 09:60:03 GMT")
    assert_nil http("Sun, 01 Nov 2026 09:05:61 GMT")
    assert_nil http("Sun, 1 Nov 2026 09:05:03 GMT")
    assert_nil http("Sun, 01 Nov 2026 09:05:03 UTC")
  end

  def test_parses_iso8601_offsets
    assert_equal NOON, iso("2026-11-01T09:05:03Z")
    assert_equal NOON, iso("2026-11-01T18:05:03+09:00")
    assert_equal NOON, iso("2026-11-01T18:05:03+0900")
    assert_equal NOON, iso("2026-11-01T18:05:03+09")
    assert_equal NOON, iso(" 2026-11-01t03:35:03-05:30 ")
  end

  def test_parses_an_iso8601_fraction
    assert_equal "2026-11-01T09:05:03.500Z", iso("2026-11-01T09:05:03.5Z")
    assert_equal "2026-11-01T09:05:03.123Z", iso("2026-11-01T09:05:03.1239999999Z")
  end

  def test_an_iso8601_offset_carries_over_months_and_years
    assert_equal "2025-12-31T15:00:00.000Z", iso("2026-01-01T00:00:00+09:00")
    assert_equal "2027-01-01T04:00:00.000Z", iso("2026-12-31T23:00:00-05:00")
    assert_equal "2028-02-29T15:00:00.000Z", iso("2028-03-01T00:00:00+09:00")
  end

  def test_iso8601_without_a_zone_is_local_time
    assert_equal format(Time.local(2026, 11, 1, 9, 5, 3)), iso("2026-11-01T09:05:03")
  end

  def test_refuses_what_is_not_iso8601
    assert_nil iso("yesterday")
    assert_nil iso("2026-11-01")
    assert_nil iso("2026-11-01 09:05:03Z")
    assert_nil iso("2026-13-01T09:05:03Z")
    assert_nil iso("2026-11-32T09:05:03Z")
    assert_nil iso("2026-11-01T25:05:03Z")
    assert_nil iso("2026-11-01T09:05:03+24:00")
    assert_nil iso("2026-11-01T09:05:03.Z")
  end
end
