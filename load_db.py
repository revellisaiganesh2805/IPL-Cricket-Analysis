"""
Part 2: Load IPL.csv into a clean SQLite database (ipl.db).

Run from the "IPL Cricket Analysis" folder:
    python load_db.py

What it does:
  1. Reads data/IPL.csv (one row per ball)
  2. Fixes team names that changed over the years
  3. Fixes duplicate venue names and city names
  4. Builds a 'matches' table (one row per match)
  5. Builds a 'deliveries' table (one row per ball)
  6. Saves both to ipl.db and prints checks
"""

import sqlite3
import os
import pandas as pd

CSV_PATH = os.path.join("data", "IPL.csv")
DB_PATH = "ipl.db"

# ---------------------------------------------------------------
# 1. Cleaning rules
# ---------------------------------------------------------------
TEAM_MAP = {
    "Delhi Daredevils": "Delhi Capitals",
    "Kings XI Punjab": "Punjab Kings",
    "Royal Challengers Bangalore": "Royal Challengers Bengaluru",
    "Rising Pune Supergiants": "Rising Pune Supergiant",
}

# (keyword in lowercase venue name, clean venue name, city)
VENUE_RULES = [
    ("arun jaitley", "Arun Jaitley Stadium", "Delhi"),
    ("feroz shah kotla", "Arun Jaitley Stadium", "Delhi"),
    ("chinnaswamy", "M Chinnaswamy Stadium", "Bengaluru"),
    ("chidambaram", "MA Chidambaram Stadium", "Chennai"),
    ("wankhede", "Wankhede Stadium", "Mumbai"),
    ("brabourne", "Brabourne Stadium", "Mumbai"),
    ("dy patil", "Dr DY Patil Sports Academy", "Navi Mumbai"),
    ("eden gardens", "Eden Gardens", "Kolkata"),
    ("rajasekhara reddy", "Dr YS Rajasekhara Reddy ACA-VDCA Stadium", "Visakhapatnam"),
    ("himachal pradesh", "HPCA Stadium", "Dharamsala"),
    ("rajiv gandhi", "Rajiv Gandhi International Stadium", "Hyderabad"),
    ("maharashtra cricket association", "MCA Stadium", "Pune"),
    ("is bindra", "PCA IS Bindra Stadium", "Mohali"),
    ("punjab cricket association", "PCA IS Bindra Stadium", "Mohali"),
    ("maharaja yadavindra singh", "Maharaja Yadavindra Singh Stadium", "New Chandigarh"),
    ("sawai mansingh", "Sawai Mansingh Stadium", "Jaipur"),
    ("narendra modi", "Narendra Modi Stadium", "Ahmedabad"),
    ("motera", "Narendra Modi Stadium", "Ahmedabad"),
    ("zayed", "Sheikh Zayed Stadium", "Abu Dhabi"),
    ("sharjah", "Sharjah Cricket Stadium", "Sharjah"),
    ("dubai international", "Dubai International Cricket Stadium", "Dubai"),
    ("ekana", "BRSABV Ekana Cricket Stadium", "Lucknow"),
    ("barsapara", "Barsapara Cricket Stadium", "Guwahati"),
    ("vidarbha", "VCA Stadium", "Nagpur"),
    ("holkar", "Holkar Cricket Stadium", "Indore"),
    ("barabati", "Barabati Stadium", "Cuttack"),
    ("green park", "Green Park", "Kanpur"),
    ("shaheed veer narayan", "Shaheed Veer Narayan Singh Stadium", "Raipur"),
    ("jsca", "JSCA International Stadium", "Ranchi"),
    ("saurashtra", "Saurashtra Cricket Association Stadium", "Rajkot"),
    ("nehru stadium", "Nehru Stadium", "Kochi"),
    ("subrata roy", "Subrata Roy Sahara Stadium", "Pune"),
    ("kingsmead", "Kingsmead", "Durban"),
    ("newlands", "Newlands", "Cape Town"),
    ("new wanderers", "New Wanderers Stadium", "Johannesburg"),
    ("supersport", "SuperSport Park", "Centurion"),
    ("st george", "St George's Park", "Port Elizabeth"),
    ("buffalo park", "Buffalo Park", "East London"),
    ("de beers", "De Beers Diamond Oval", "Kimberley"),
    ("outsurance", "OUTsurance Oval", "Bloemfontein"),
]


def clean_venue(raw_venue, raw_city):
    v = str(raw_venue).lower()
    for key, clean, city in VENUE_RULES:
        if key in v:
            return clean, city
    # no rule matched: keep the name, fix the city spelling
    city = "Bengaluru" if raw_city == "Bangalore" else raw_city
    return raw_venue, city


# ---------------------------------------------------------------
# 2. Load
# ---------------------------------------------------------------
print("Reading", CSV_PATH, "...")
raw = pd.read_csv(CSV_PATH, low_memory=False)
print("Rows:", len(raw), "| Matches:", raw["match_id"].nunique())

for col in ["batting_team", "bowling_team", "toss_winner", "match_won_by", "superover_winner"]:
    raw[col] = raw[col].replace(TEAM_MAP)

# ---------------------------------------------------------------
# 3. deliveries table (one row per ball)
# ---------------------------------------------------------------
d = raw.copy()
d["is_super_over"] = (d["innings"] > 2).astype(int)
d["over_no"] = d["over"] + 1                       # 1 to 20 instead of 0 to 19
d["is_wicket"] = (d["wicket_kind"].notna() & (d["wicket_kind"] != "retired hurt")).astype(int)
d["is_four"] = ((d["runs_batter"] == 4) & (d["runs_not_boundary"] == False)).astype(int)
d["is_six"] = ((d["runs_batter"] == 6) & (d["runs_not_boundary"] == False)).astype(int)

deliveries = d[[
    "match_id", "innings", "is_super_over", "over_no", "ball",
    "batting_team", "bowling_team", "batter", "non_striker", "bowler",
    "runs_batter", "runs_extras", "runs_total", "extra_type", "valid_ball",
    "is_wicket", "wicket_kind", "player_out", "bowler_wicket",
    "is_four", "is_six", "team_runs", "team_balls", "team_wicket",
]].copy()
deliveries.insert(0, "delivery_id", range(1, len(deliveries) + 1))

# ---------------------------------------------------------------
# 4. matches table (one row per match)
# ---------------------------------------------------------------
first = raw.sort_values(["match_id", "innings", "over", "ball"]).groupby("match_id").first()

# team batting first / second (regular innings only)
reg = raw[raw["innings"] <= 2]
bat1 = reg[reg["innings"] == 1].groupby("match_id")["batting_team"].first()
# team batting second = the team that bowled in innings 1 (works even if match had no 2nd innings)
bat2 = reg[reg["innings"] == 1].groupby("match_id")["bowling_team"].first()

# innings totals (regular innings only)
tot = reg.groupby(["match_id", "innings"]).agg(
    runs=("runs_total", "sum"),
    wkts=("team_wicket", "max"),
).unstack()

m = pd.DataFrame(index=first.index)
m["match_date"] = first["date"]
m["season"] = pd.to_datetime(first["date"]).dt.year        # clean year: 2008 ... 2025
m["stage"] = first["stage"].replace("Unknown", "League")
m["is_playoff"] = (m["stage"] != "League").astype(int)

clean = [clean_venue(v, c) for v, c in zip(first["venue"], first["city"])]
m["venue"] = [c[0] for c in clean]
m["city"] = [c[1] for c in clean]

m["team1"] = bat1                      # batted first
m["team2"] = bat2                      # batted second
m["toss_winner"] = first["toss_winner"]
m["toss_decision"] = first["toss_decision"]

# result type and winner
m["result_type"] = first["result_type"].fillna("normal")
winner = first["match_won_by"].where(first["match_won_by"] != "Unknown")
# tied matches were decided by a super over
winner = winner.fillna(first["superover_winner"])
m["winner"] = winner                   # stays empty for 'no result' matches

# win margin: "140 runs" -> type 'runs', value 140
margin = first["win_outcome"].str.extract(r"(\d+)\s+(runs|wickets)")
m["win_margin"] = pd.to_numeric(margin[0])
m["win_margin_type"] = margin[1]

m["dl_method"] = first["method"].notna().astype(int)
m["player_of_match"] = first["player_of_match"]

m["inn1_runs"] = tot[("runs", 1)]
m["inn1_wickets"] = tot[("wkts", 1)]
m["inn2_runs"] = tot[("runs", 2)]
m["inn2_wickets"] = tot[("wkts", 2)]

# helper flags used in the analysis later
has_winner = m["winner"].notna()
m["toss_winner_won_match"] = (m["toss_winner"] == m["winner"]).where(has_winner).astype("Int64")
m["batting_first_won"] = (m["team1"] == m["winner"]).where(has_winner).astype("Int64")

matches = m.reset_index()

# ---------------------------------------------------------------
# 5. Write to SQLite
# ---------------------------------------------------------------
if os.path.exists(DB_PATH):
    os.remove(DB_PATH)

con = sqlite3.connect(DB_PATH)
matches.to_sql("matches", con, index=False)
deliveries.to_sql("deliveries", con, index=False)

con.execute("CREATE UNIQUE INDEX idx_matches_id ON matches(match_id)")
con.execute("CREATE INDEX idx_del_match ON deliveries(match_id)")
con.execute("CREATE INDEX idx_del_batter ON deliveries(batter)")
con.execute("CREATE INDEX idx_del_bowler ON deliveries(bowler)")
con.commit()

# ---------------------------------------------------------------
# 6. Checks
# ---------------------------------------------------------------
print("\n=== CHECKS ===")
q = lambda sql: pd.read_sql(sql, con)

print("\nTable sizes:")
print(q("SELECT (SELECT COUNT(*) FROM matches) AS matches, (SELECT COUNT(*) FROM deliveries) AS deliveries").to_string(index=False))

print("\nMatches per season:")
print(q("SELECT season, COUNT(*) AS matches FROM matches GROUP BY season ORDER BY season").to_string(index=False))

print("\nTeams (should be 15 clean names):")
print(q("SELECT team1 AS team FROM matches UNION SELECT team2 FROM matches ORDER BY 1").to_string(index=False))

print("\nResult types:")
print(q("SELECT result_type, COUNT(*) AS n FROM matches GROUP BY result_type").to_string(index=False))

print("\nVenues:", q("SELECT COUNT(DISTINCT venue) AS n FROM matches").iloc[0, 0])

print("\nSample matches:")
print(q("SELECT match_id, match_date, team1, team2, winner, win_margin, win_margin_type, venue FROM matches LIMIT 3").to_string(index=False))

con.close()
print("\nDone. Database saved as", DB_PATH)
