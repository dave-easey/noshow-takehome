#!/usr/bin/env python3
"""Recompute clinic_daily_metrics in plain Python and compare it to the dbt output.

An independent check on the numbers: it reads the raw CSVs directly (no SQL,
no dbt) and applies the decisions in NOTES.md. Any cell that differs from
output/clinic_daily_metrics.csv is printed.

Usage: python scripts/verify_numbers.py [data_dir] [output_csv]
"""
import csv
import sys
from collections import defaultdict
from datetime import datetime
from pathlib import Path
from statistics import mean
from zoneinfo import ZoneInfo, available_timezones

ROOT = Path(__file__).resolve().parent.parent
OUTCOMES = {"cancelled", "arrived", "no_show"}


def parse_time(text):
    """Parse an ISO 8601 timestamp; None if blank or unparseable."""
    try:
        return datetime.fromisoformat((text or "").strip().replace("Z", "+00:00"))
    except ValueError:
        return None


def load_timezones(path):
    """clinic_id -> timezone, skipping invalid timezones and keeping one row per clinic."""
    valid = available_timezones()
    timezones = {}
    with open(path, newline="", encoding="utf-8-sig") as f:
        for row in csv.DictReader(f):
            clinic_id, timezone = row["clinic_id"].strip(), row["timezone"].strip()
            if timezone in valid:
                timezones.setdefault(clinic_id, timezone)
    return timezones


def load_events(path):
    """Read events, normalise them, and drop resends (keep earliest ingested)."""
    with open(path, newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))

    events = {}
    for row in rows:
        event = {
            "event_id": row["event_id"].strip(),
            "booking_id": row["booking_id"].strip(),
            "clinic_id": row["clinic_id"].strip(),
            "event_type": row["event_type"].strip().lower(),
            "occurred_at": parse_time(row["occurred_at"]),
            "ingested_at": parse_time(row["ingested_at"]),
            "appointment_start": parse_time(row["appointment_start"]),
        }
        if not event["booking_id"] or event["occurred_at"] is None:
            continue  # can't be placed in any booking's history
        key = (event["booking_id"], event["event_type"],
               event["occurred_at"], event["appointment_start"])
        kept = events.get(key)
        if kept is None or (event["ingested_at"], event["event_id"]) < (kept["ingested_at"], kept["event_id"]):
            events[key] = event
    return list(events.values())


def latest(events):
    return max(events, key=lambda e: (e["occurred_at"], e["ingested_at"], e["event_id"]))


def build_bookings(events, timezones):
    by_booking = defaultdict(list)
    for event in events:
        by_booking[event["booking_id"]].append(event)

    bookings = []
    for booking_events in by_booking.values():
        changes = [e for e in booking_events
                   if e["event_type"] in ("booked", "rescheduled") and e["appointment_start"]]
        if not changes:
            continue
        current = latest(changes)
        if current["clinic_id"] not in timezones:
            continue

        # Without a booked event, the booking existed by its earliest event.
        booked_times = [e["occurred_at"] for e in booking_events if e["event_type"] == "booked"]
        first_booked_at = min(booked_times or [e["occurred_at"] for e in booking_events])
        seconds = (current["appointment_start"] - first_booked_at).total_seconds()
        lead_time = max(seconds / 86400, 0)

        outcome_events = [e for e in booking_events if e["event_type"] in OUTCOMES]
        local_start = current["appointment_start"].astimezone(ZoneInfo(timezones[current["clinic_id"]]))

        bookings.append({
            "clinic_id": current["clinic_id"],
            "appointment_date": local_start.date().isoformat(),
            "lead_time": lead_time,
            "outcome": latest(outcome_events)["event_type"] if outcome_events else None,
        })
    return bookings


def daily_metrics(bookings):
    groups = defaultdict(list)
    for booking in bookings:
        groups[(booking["clinic_id"], booking["appointment_date"])].append(booking)

    metrics = {}
    for key, group in groups.items():
        outcomes = [b["outcome"] for b in group]
        attended, no_shows = outcomes.count("arrived"), outcomes.count("no_show")
        lead_times = [b["lead_time"] for b in group]
        metrics[key] = {
            "total_bookings": len(group),
            "cancelled": outcomes.count("cancelled"),
            "attended": attended,
            "no_shows": no_shows,
            "no_show_rate": no_shows / (attended + no_shows) if attended + no_shows else None,
            "avg_lead_time_days": mean(lead_times),
        }
    return metrics


def matches(expected, actual_text, decimals):
    if expected is None:
        return actual_text == ""
    return actual_text != "" and abs(float(actual_text) - expected) <= 0.5 * 10 ** -decimals + 1e-9


def main():
    data_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "data"
    output = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / "output" / "clinic_daily_metrics.csv"

    timezones = load_timezones(data_dir / "clinics.csv")
    expected = daily_metrics(build_bookings(load_events(data_dir / "booking_events.csv"), timezones))

    with open(output, newline="") as f:
        actual = {(r["clinic_id"], r["appointment_date"]): r for r in csv.DictReader(f)}

    problems = [f"missing row {k}" for k in expected.keys() - actual.keys()]
    problems += [f"unexpected row {k}" for k in actual.keys() - expected.keys()]
    for key in expected.keys() & actual.keys():
        want, got = expected[key], actual[key]
        for column in ("total_bookings", "cancelled", "attended", "no_shows"):
            if int(got[column]) != want[column]:
                problems.append(f"{key} {column}: expected {want[column]}, got {got[column]}")
        for column, decimals in (("no_show_rate", 4), ("avg_lead_time_days", 2)):
            if not matches(want[column], got[column], decimals):
                problems.append(f"{key} {column}: expected {want[column]}, got {got[column]!r}")

    for problem in problems[:20]:
        print(problem)
    print(f"{len(expected)} rows recomputed, {len(problems)} differences.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
