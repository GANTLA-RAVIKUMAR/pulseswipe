#!/usr/bin/env python3
"""Generate 100 dummy Indian users + uploads into their favourite categories.

Outputs (deterministic, seed 42):
  * lib/demo_data_generated.dart — seedDummyUsers + seedUploadCards (Dart literals)
  * Appends profiles/news_cards inserts to supabase/seed.sql (idempotent).

Upload headlines <=10 words and summaries land on exactly 60 words
(55-65 rule) by construction: templates are padded with sized closer
chunks and asserted before anything is written.
"""

import random
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DART_OUT = ROOT / "lib" / "demo_data_generated.dart"
SEED_SQL = ROOT / "supabase" / "seed.sql"

RNG = random.Random(42)

FIRST = [
    "Aarav", "Vivaan", "Aditya", "Arjun", "Sai", "Reyansh", "Krishna", "Ishaan",
    "Rohan", "Kabir", "Ananya", "Aadhya", "Diya", "Myra", "Sara", "Ira",
    "Prisha", "Navya", "Anika", "Zara", "Priya", "Rahul", "Sneha", "Vikram",
    "Meera", "Kiran", "Ravi", "Deepa", "Manoj", "Sunita", "Amit", "Pooja",
    "Rajesh", "Kavita", "Nikhil", "Divya", "Varun", "Shreya", "Karthik",
    "Lakshmi", "Arun", "Nisha", "Sanjay", "Ritu", "Manish", "Geeta", "Ashok",
    "Preeti", "Vijay", "Seema", "Rakesh", "Anita", "Suraj", "Neha", "Deepak",
    "Pallavi", "Imran", "Fatima", "Yusuf", "Ayesha", "Omar", "Sana", "Bilal",
    "Zoya", "Harpreet", "Simran", "Gurpreet", "Manpreet", "Navdeep", "Jasleen",
    "Arshdeep", "Harman", "Prabhjot",
]
LAST = [
    "Sharma", "Verma", "Patel", "Kumar", "Singh", "Gupta", "Mehta", "Shah",
    "Iyer", "Reddy", "Nair", "Rao", "Kulkarni", "Patil", "Deshmukh", "Joshi",
    "Khan", "Ahmed", "Ali", "Hussain", "Kaur", "Gill", "Sidhu", "Brar",
    "Cheema", "Malhotra", "Kapoor", "Arora", "Bhatia", "Chopra", "Khanna",
    "Bose", "Das", "Ghosh", "Mukherjee", "Banerjee", "Pillai", "Menon",
    "Shetty", "Kamath", "Hegde", "Bhat", "Pai", "Shenoy", "Raju", "Prasad",
    "Murthy", "Gowda", "Raman", "Swamy",
]
CITIES = [
    "Pune", "Mumbai", "Delhi", "Bengaluru", "Hyderabad", "Chennai", "Kolkata",
    "Ahmedabad", "Surat", "Jaipur", "Lucknow", "Kanpur", "Nagpur", "Indore",
    "Thane", "Bhopal", "Patna", "Vadodara", "Ludhiana", "Agra", "Nashik",
    "Rajkot", "Varanasi", "Srinagar", "Amritsar", "Ranchi", "Raipur", "Kochi",
    "Guwahati", "Chandigarh", "Jodhpur", "Madurai", "Mysuru", "Vijayawada",
    "Gorakhpur", "Warangal", "Salem", "Guntur", "Dhanbad", "Meerut",
]
CATEGORIES = ["local", "stock", "sports", "movies", "tech"]
COMPANIES = ["Reliance", "TCS", "Infosys", "HDFC Bank", "HCLTech", "Sun Pharma", "Maruti Suzuki", "Titan", "Bajaj Finance", "Tech Mahindra"]
FILMS = ["Monsoon Hearts", "Delhi Junction", "Silent River", "Last Train", "City Lights"]
APPS = ["PayBharat", "KisanSetu", "StudySaathi", "SehatLink", "MandiRate"]
TIMES = ["12m ago", "38m ago", "1h ago", "2h ago", "3h ago", "5h ago", "8h ago"]

HEADLINES = {
    "local": [
        "{city} metro extension approved, work begins next month",
        "New flyover opens in {city}, cutting traffic jams daily",
        "{city} schools announce holiday list for monsoon season",
        "Water supply timing changed in {city} ahead of summer",
    ],
    "stock": [
        "{company} shares jump after strong quarterly results announced",
        "Banking stocks rally as Sensex gains for third session",
        "Rupee edges higher against dollar on foreign inflow data",
    ],
    "sports": [
        "{player} scores winning runs in district cricket final",
        "{city} athlete wins national title in weightlifting event",
        "{team} lifts trophy after thrilling final match victory",
    ],
    "movies": [
        "{film} teaser crosses million views within hours of release",
        "Critics praise {film} performances at film festival premiere",
        "{film} trailer trending top across social media platforms",
    ],
    "tech": [
        "{app} launches regional language support for Indian users",
        "Startup from {city} raises funds to expand drone delivery",
        "New UPI feature simplifies payments for small shopkeepers",
    ],
}

# Each template aims at 52-58 words; padder tops up to exactly 60.
SUMMARIES = {
    "local": [
        "{city} officials on Monday approved the much-awaited infrastructure plan after months of consultation and review meetings across departments. Residents welcomed the decision but asked for clear timelines and regular progress updates during construction. Work is expected to begin next month, with officials promising minimal disruption to daily travel and local businesses in surrounding areas.",
        "Commuters in {city} welcomed the new transport update on Tuesday, saying journeys across busy junctions should finally become faster and less stressful during peak hours. Authorities said services will be increased gradually as more vehicles join the fleet this quarter. Shopkeepers near major stations expect better footfall, while students praised the affordable monthly passes announced for daily travellers.",
    ],
    "stock": [
        "{company} shares rose on Tuesday after the company reported better-than-expected quarterly numbers, helped by strong demand and controlled costs. Analysts said volume growth beat estimates across most segments. Brokerages kept positive ratings but flagged valuation concerns after the sharp move. Investors were advised to track commodity prices and global cues closely in coming sessions before adding fresh positions cautiously.",
        "Indian markets ended higher on Wednesday as banking and financial stocks led gains for the third straight session. Foreign inflows supported sentiment, while the rupee stayed steady against the dollar. Market breadth remained positive, with advancers comfortably outnumbering decliners on exchanges. Dealers said traders are now watching inflation data and global developments before making bigger bets in coming weeks.",
    ],
    "sports": [
        "{player} played a match-winning knock in the district cricket final on Sunday, guiding the team home in a tense chase. Coaches praised the temperament shown under pressure and the smart rotation of strike during the middle overs. Teammates celebrated the victory with supporters at the ground. Selectors are watching the youngster ahead of state camp selections.",
        "{team} lifted the trophy after a final on Saturday, winning a contest that went down to the last over. The captain credited disciplined bowling in the death overs and sharp fielding throughout the match. Fans celebrated after the presentation ceremony ended. The coaching staff said the title is a reward for months of training and belief among a squad.",
    ],
    "movies": [
        "The teaser of {film} crossed a million views within hours of its release on Monday, sparking reactions from fans. Viewers praised the background score and the lead pair chemistry shown in the clip. Trade watchers expect advance interest if the buzz sustains. The makers are to announce the trailer launch date, music release schedule, and theatrical plans this week.",
        "Critics at the film festival premiere praised {film} for its storytelling and performances by the lead actors. The director said the story draws from real events in a small town and took two years to film. Audiences gave the movie an ovation. Distributors are negotiating screening rights, with a theatrical release expected during the upcoming festive season across cities.",
    ],
    "tech": [
        "{app} announced regional language support on Tuesday, aiming to make its services easier for first-time users across India. The update adds voice-assisted navigation and simpler onboarding in several languages. Company executives said testing with rural users shaped the design. Early response from pilot cities was positive, and a rollout across states is planned over the next two months, officials confirmed.",
        "A startup from {city} has raised funding to expand its drone delivery network for medicines and everyday essentials. Founders said the capital will fund safer flight systems, trained pilots, and partnerships with pharmacies. Aviation approvals are being completed in phases. If trials succeed, deliveries could reach remote neighbourhoods faster during emergencies, potentially transforming how small cities receive supplies every day.",
    ],
}

CLOSERS = {
    1: "today",
    2: "this week",
    3: "across the city",
    4: "officials said on Monday",
    5: "residents said on Monday morning",
    6: "officials confirmed in a statement today",
    7: "local residents welcomed the development warmly",
    8: "officials confirmed the plan in a statement today",
}


def words_of(text):
    return len(text.split())


def pad_to_60(summary: str) -> str:
    words = summary.rstrip(".")
    count = words_of(words)
    if count > 60:
        raise ValueError(f"summary template too long ({count} words): {summary[:60]}...")
    remaining = 60 - count
    while remaining > 0:
        size = min(remaining, 8)
        # use largest closer that fits; sizes 1..8 all exist except need exact remainders
        while size not in CLOSERS:
            size -= 1
        words = f"{words}, {CLOSERS[size]}"
        remaining -= size
    result = words + "."
    assert 55 <= words_of(result) <= 65, words_of(result)
    return result


def slug(text):
    return re.sub(r"[^a-z0-9]", "", text.lower())


def make_users():
    pairs = set()
    users = []
    handles = set()
    idx = 0
    while len(users) < 100:
        first = RNG.choice(FIRST)
        last = RNG.choice(LAST)
        if (first, last) in pairs:
            continue
        pairs.add((first, last))
        name = f"{first} {last}"
        city = RNG.choice(CITIES)
        styles = [
            f"@{slug(first)}{slug(last)}",
            f"@{slug(first)}_{slug(city)}",
            f"@{slug(first)}{slug(last[0])}",
            f"@{slug(first)}.{slug(last)}",
        ]
        base_handle = styles[len(users) % len(styles)]
        handle = base_handle
        n = 2
        while handle in handles:
            handle = f"{base_handle}{n}"
            n += 1
        handles.add(handle)
        primary = RNG.choice(CATEGORIES)
        others = [c for c in CATEGORIES if c != primary]
        RNG.shuffle(others)
        favourites = [primary] + others[: RNG.choice([1, 1, 2])]
        users.append({
            "id": f"u{idx:03d}-{slug(first)}-{slug(last)}",
            "name": name,
            "handle": handle,
            "city": city,
            "favourites": favourites,
            "first": first,
            "uploads": 0,
        })
        idx += 1
    return users


def make_cards(users):
    shuffled = users[:]
    RNG.shuffle(shuffled)
    chosen = shuffled[:24]
    jobs = []  # (user, favourites_slot)
    for u in chosen:
        jobs.append((u, 0))
    for u in chosen[:6]:
        jobs.append((u, 1))

    cards = []
    for i, (user, slot) in enumerate(jobs):
        favourites = user["favourites"]
        category = favourites[slot] if slot < len(favourites) else favourites[0]
        slots = {
            "city": user["city"],
            "company": RNG.choice(COMPANIES),
            "player": f"{user['first']} {RNG.choice(LAST)}",
            "film": RNG.choice(FILMS),
            "app": RNG.choice(APPS),
            "team": f"{user['city']} Royals",
        }
        headline_template = RNG.choice(HEADLINES[category])
        headline = headline_template.format(**slots)
        assert words_of(headline) <= 10, (headline, words_of(headline))
        summary_template = RNG.choice(SUMMARIES[category])
        summary = pad_to_60(summary_template.format(**slots))
        tags_pool = {
            "local": [slug(user["city"]), "city", "update"],
            "stock": ["markets", "india", "investing"],
            "sports": ["sports", "india", "match"],
            "movies": ["cinema", "bollywood", "trailer"],
            "tech": ["tech", "india", "startup"],
        }
        cards.append({
            "id": f"upload-{user['id']}-{slot}",
            "category": category,
            "headline": headline,
            "summary": summary,
            "sourceTag": "User Submitted",
            "authorHandle": user["handle"],
            "authorName": user["name"],
            "timeLabel": TIMES[i % len(TIMES)],
            "vScore": RNG.choice([58, 64, 67, 71, 73, 76, 79, 82]),
            "tags": tags_pool[category],
            "location": user["city"] if category == "local" else None,
            "sharedByHandle": None,
            "likeCount": RNG.randrange(120, 4200),
            "viewCount": RNG.randrange(400, 15000),
            "commentCount": RNG.randrange(15, 420),
            "shareCount": RNG.randrange(8, 640),
            "coverIndex": i % 4,
        })
        user["uploads"] += 1
    return cards


def dart_str(value):
    if value is None:
        return "null"
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'") + "'"


def sql_str(value):
    if value is None:
        return "null"
    return "'" + value.replace("'", "''") + "'"


def main() -> int:
    users = make_users()
    cards = make_cards(users)

    dart = []
    dart.append("// GENERATED by tool/gen_dummy_data.py (seed 42) — do not edit by hand.")
    dart.append("// 100 dummy Indian users with favourite categories + their uploads.")
    dart.append("")
    dart.append("import 'models.dart';")
    dart.append("")
    dart.append("const List<DummyUser> seedDummyUsers = [")
    for u in users:
        favs = ", ".join(f"NewsCategory.{c}" for c in u["favourites"])
        dart.append("  DummyUser(")
        dart.append(f"    id: {dart_str(u['id'])},")
        dart.append(f"    name: {dart_str(u['name'])},")
        dart.append(f"    handle: {dart_str(u['handle'])},")
        dart.append(f"    city: {dart_str(u['city'])},")
        dart.append(f"    favoriteCategories: [{favs}],")
        dart.append("  ),")
    dart.append("];")
    dart.append("")
    dart.append("const List<NewsCard> seedUploadCards = [")
    for c in cards:
        dart.append("  NewsCard(")
        dart.append(f"    id: {dart_str(c['id'])},")
        dart.append(f"    category: NewsCategory.{c['category']},")
        dart.append(f"    headline: {dart_str(c['headline'])},")
        dart.append(f"    summary: {dart_str(c['summary'])},")
        dart.append(f"    sourceTag: {dart_str(c['sourceTag'])},")
        dart.append(f"    authorHandle: {dart_str(c['authorHandle'])},")
        dart.append(f"    authorName: {dart_str(c['authorName'])},")
        dart.append(f"    timeLabel: {dart_str(c['timeLabel'])},")
        dart.append(f"    vScore: {c['vScore']},")
        dart.append(f"    tags: [{', '.join(dart_str(t) for t in c['tags'])}],")
        if c["location"]:
            dart.append(f"    location: {dart_str(c['location'])},")
        dart.append(f"    likeCount: {c['likeCount']},")
        dart.append(f"    viewCount: {c['viewCount']},")
        dart.append(f"    commentCount: {c['commentCount']},")
        dart.append(f"    shareCount: {c['shareCount']},")
        dart.append(f"    coverIndex: {c['coverIndex']},")
        dart.append("  ),")
    dart.append("];")
    dart.append("")
    DART_OUT.write_text("\n".join(dart), encoding="utf-8")

    # Append SQL to seed.sql (idempotent).
    sql_lines = [
        "",
        "-- Dummy users + uploads (tool/gen_dummy_data.py) — profiles + user-submitted cards.",
    ]
    for u in users:
        favs = "array[" + ",".join(sql_str(c) for c in u["favourites"]) + "]::text[]"
        sql_lines.append(
            "insert into public.profiles (id, name, handle, city, favorite_categories) values ("
            + ", ".join([sql_str(u["id"]), sql_str(u["name"]), sql_str(u["handle"]), sql_str(u["city"]), favs])
            + ") on conflict (id) do nothing;"
        )
    for c in cards:
        tags_sql = "array[" + ",".join(sql_str(t) for t in c["tags"]) + "]::text[]"
        sql_lines.append(
            "insert into public.news_cards (id, category, headline, summary, source_tag, "
            "author_handle, author_name, time_label, v_score, tags, location, "
            "shared_by_handle, like_count, view_count, comment_count, share_count, cover_index) values ("
            + ", ".join([
                sql_str(c["id"]), sql_str(c["category"]), sql_str(c["headline"]), sql_str(c["summary"]),
                sql_str(c["sourceTag"]), sql_str(c["authorHandle"]), sql_str(c["authorName"]),
                sql_str(c["timeLabel"]), str(c["vScore"]), tags_sql, sql_str(c["location"]),
                sql_str(c["sharedByHandle"]), str(c["likeCount"]), str(c["viewCount"]), str(c["commentCount"]),
                str(c["shareCount"]), str(c["coverIndex"]),
            ])
            + ") on conflict (id) do nothing;"
        )
    # Strip any previous generated block, then append fresh.
    seed = SEED_SQL.read_text(encoding="utf-8")
    marker = "-- Dummy users + uploads (tool/gen_dummy_data.py)"
    if marker in seed:
        seed = seed.split(marker)[0].rstrip() + "\n"
    SEED_SQL.write_text(seed + "\n".join(sql_lines) + "\n", encoding="utf-8")

    uploads_by_cat = {}
    for c in cards:
        uploads_by_cat[c["category"]] = uploads_by_cat.get(c["category"], 0) + 1
    print(f"users={len(users)} uploads={len(cards)} byCategory={uploads_by_cat}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
