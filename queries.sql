-- ============================================================
-- IPL Cricket Analysis - Part 3: SQL queries
-- Run ONE query at a time: highlight it with the mouse, then press Ctrl+Enter
-- ============================================================

-- Q1. Team win record (excludes no-result matches)
WITH team_games AS (
    SELECT team1 AS team, winner FROM matches WHERE winner IS NOT NULL
    UNION ALL
    SELECT team2 AS team, winner FROM matches WHERE winner IS NOT NULL
)
SELECT team,
       COUNT(*) AS played,
       SUM(CASE WHEN team = winner THEN 1 ELSE 0 END) AS won,
       ROUND(100.0 * SUM(CASE WHEN team = winner THEN 1 ELSE 0 END) / COUNT(*), 1) AS win_pct
FROM team_games
GROUP BY team
HAVING played >= 30
ORDER BY win_pct DESC;

-- Q2. Does winning the toss help? (overall)
SELECT COUNT(*) AS matches,
       SUM(toss_winner_won_match) AS toss_winner_won,
       ROUND(100.0 * SUM(toss_winner_won_match) / COUNT(*), 1) AS toss_win_pct
FROM matches
WHERE winner IS NOT NULL;

-- Q3. Toss decision: bat or field, and how each worked out
SELECT toss_decision,
       COUNT(*) AS times_chosen,
       SUM(toss_winner_won_match) AS won_match,
       ROUND(100.0 * SUM(toss_winner_won_match) / COUNT(*), 1) AS win_pct
FROM matches
WHERE winner IS NOT NULL
GROUP BY toss_decision;

-- Q4. Batting first vs chasing, season by season
SELECT season,
       COUNT(*) AS matches,
       SUM(batting_first_won) AS bat_first_wins,
       COUNT(*) - SUM(batting_first_won) AS chase_wins,
       ROUND(100.0 * SUM(batting_first_won) / COUNT(*), 1) AS bat_first_win_pct
FROM matches
WHERE winner IS NOT NULL
GROUP BY season
ORDER BY season;

-- Q5. Top 10 run scorers of all time (JOIN: deliveries + matches)
SELECT d.batter,
       SUM(d.runs_batter) AS runs,
       COUNT(DISTINCT d.match_id) AS matches,
       SUM(d.is_four) AS fours,
       SUM(d.is_six) AS sixes,
       ROUND(100.0 * SUM(d.runs_batter) /
             SUM(CASE WHEN d.extra_type IS NULL OR d.extra_type NOT LIKE '%wides%' THEN 1 ELSE 0 END), 1) AS strike_rate
FROM deliveries d
JOIN matches m ON m.match_id = d.match_id
WHERE d.is_super_over = 0
GROUP BY d.batter
ORDER BY runs DESC
LIMIT 10;

-- Q6. Top 10 wicket takers (bowler_wicket = wicket credited to the bowler, no run-outs)
SELECT bowler,
       SUM(bowler_wicket) AS wickets,
       ROUND(1.0 * SUM(runs_total - CASE WHEN extra_type LIKE '%byes%' OR extra_type LIKE '%legbyes%' THEN runs_extras ELSE 0 END)
             / (SUM(valid_ball) / 6.0), 2) AS economy
FROM deliveries
WHERE is_super_over = 0
GROUP BY bowler
ORDER BY wickets DESC
LIMIT 10;

-- Q7. Best venues for scoring (average 1st innings score, min 20 matches)
SELECT venue, city,
       COUNT(*) AS matches,
       ROUND(AVG(inn1_runs), 1) AS avg_first_innings,
       ROUND(100.0 * SUM(batting_first_won) / COUNT(*), 1) AS bat_first_win_pct
FROM matches
WHERE winner IS NOT NULL
GROUP BY venue, city
HAVING matches >= 20
ORDER BY avg_first_innings DESC;

-- Q8. Run rate by phase of the innings: powerplay, middle, death
SELECT CASE WHEN over_no <= 6 THEN '1. Powerplay (1-6)'
            WHEN over_no <= 15 THEN '2. Middle (7-15)'
            ELSE '3. Death (16-20)' END AS phase,
       ROUND(6.0 * SUM(runs_total) / SUM(valid_ball), 2) AS run_rate,
       ROUND(100.0 * SUM(is_wicket) / SUM(valid_ball), 2) AS wickets_per_100_balls
FROM deliveries
WHERE is_super_over = 0
GROUP BY phase
ORDER BY phase;

-- Q9. Run rate by phase AND season (JOIN: shows how T20 has got faster)
SELECT m.season,
       ROUND(6.0 * SUM(CASE WHEN d.over_no <= 6 THEN d.runs_total END) /
             SUM(CASE WHEN d.over_no <= 6 THEN d.valid_ball END), 2) AS powerplay_rr,
       ROUND(6.0 * SUM(CASE WHEN d.over_no > 15 THEN d.runs_total END) /
             SUM(CASE WHEN d.over_no > 15 THEN d.valid_ball END), 2) AS death_rr
FROM deliveries d
JOIN matches m ON m.match_id = d.match_id
WHERE d.is_super_over = 0
GROUP BY m.season
ORDER BY m.season;

-- Q10. Player of the Match leaders
SELECT player_of_match, COUNT(*) AS awards
FROM matches
WHERE player_of_match IS NOT NULL
GROUP BY player_of_match
ORDER BY awards DESC
LIMIT 10;

-- Q11. Toss effect by team: do some teams use the toss better?
SELECT toss_winner AS team,
       COUNT(*) AS tosses_won,
       SUM(toss_winner_won_match) AS then_won_match,
       ROUND(100.0 * SUM(toss_winner_won_match) / COUNT(*), 1) AS pct
FROM matches
WHERE winner IS NOT NULL
GROUP BY toss_winner
HAVING tosses_won >= 30
ORDER BY pct DESC;

-- Q12. Highest team totals ever (JOIN back to match details)
SELECT m.match_date, m.team1 AS batting_team, m.inn1_runs AS total, m.team2 AS opponent, m.venue
FROM matches m
ORDER BY m.inn1_runs DESC
LIMIT 10;

-- ============================================================
-- FULL VERSION ADDITIONS: Q13 to Q26
-- Player-level deep dives, season awards, chase analysis
-- ============================================================

-- Q13. Best finishers: batters in the death overs (16-20), min 300 balls
SELECT batter,
       SUM(runs_batter) AS death_runs,
       SUM(CASE WHEN extra_type IS NULL OR extra_type NOT LIKE '%wides%' THEN 1 ELSE 0 END) AS balls,
       ROUND(100.0 * SUM(runs_batter) /
             SUM(CASE WHEN extra_type IS NULL OR extra_type NOT LIKE '%wides%' THEN 1 ELSE 0 END), 1) AS strike_rate,
       SUM(is_six) AS sixes
FROM deliveries
WHERE is_super_over = 0 AND over_no >= 16
GROUP BY batter
HAVING balls >= 300
ORDER BY strike_rate DESC
LIMIT 10;

-- Q14. Best death-over bowlers by economy (overs 16-20), min 300 legal balls
SELECT bowler,
       SUM(valid_ball) AS legal_balls,
       SUM(bowler_wicket) AS wickets,
       ROUND(6.0 * SUM(runs_total - CASE WHEN extra_type LIKE '%byes%' THEN runs_extras ELSE 0 END)
             / SUM(valid_ball), 2) AS economy
FROM deliveries
WHERE is_super_over = 0 AND over_no >= 16
GROUP BY bowler
HAVING legal_balls >= 300
ORDER BY economy ASC
LIMIT 10;

-- Q15. Best powerplay bowlers by economy (overs 1-6), min 300 legal balls
SELECT bowler,
       SUM(valid_ball) AS legal_balls,
       SUM(bowler_wicket) AS wickets,
       ROUND(6.0 * SUM(runs_total - CASE WHEN extra_type LIKE '%byes%' THEN runs_extras ELSE 0 END)
             / SUM(valid_ball), 2) AS economy
FROM deliveries
WHERE is_super_over = 0 AND over_no <= 6
GROUP BY bowler
HAVING legal_balls >= 300
ORDER BY economy ASC
LIMIT 10;

-- Q16. Most centuries and fifties (one row per batter innings, then count)
WITH innings_scores AS (
    SELECT match_id, innings, batter, SUM(runs_batter) AS score
    FROM deliveries
    WHERE is_super_over = 0
    GROUP BY match_id, innings, batter
)
SELECT batter,
       SUM(CASE WHEN score >= 100 THEN 1 ELSE 0 END) AS hundreds,
       SUM(CASE WHEN score >= 50 AND score < 100 THEN 1 ELSE 0 END) AS fifties,
       MAX(score) AS highest_score
FROM innings_scores
GROUP BY batter
ORDER BY hundreds DESC, fifties DESC
LIMIT 10;

-- Q17. Highest individual scores (JOIN to show opponent and venue)
WITH innings_scores AS (
    SELECT match_id, batter, batting_team, bowling_team, SUM(runs_batter) AS score
    FROM deliveries
    WHERE is_super_over = 0
    GROUP BY match_id, innings, batter, batting_team, bowling_team
)
SELECT i.batter, i.score, i.batting_team, i.bowling_team AS against, m.match_date, m.venue
FROM innings_scores i
JOIN matches m ON m.match_id = i.match_id
ORDER BY i.score DESC
LIMIT 10;

-- Q18. Orange Cap: top run scorer in every season (window function)
WITH season_runs AS (
    SELECT m.season, d.batter, SUM(d.runs_batter) AS runs
    FROM deliveries d
    JOIN matches m ON m.match_id = d.match_id
    WHERE d.is_super_over = 0
    GROUP BY m.season, d.batter
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY season ORDER BY runs DESC) AS rn
    FROM season_runs
)
SELECT season, batter, runs FROM ranked WHERE rn = 1 ORDER BY season;

-- Q19. Purple Cap: top wicket taker in every season (window function)
WITH season_wkts AS (
    SELECT m.season, d.bowler, SUM(d.bowler_wicket) AS wickets
    FROM deliveries d
    JOIN matches m ON m.match_id = d.match_id
    WHERE d.is_super_over = 0
    GROUP BY m.season, d.bowler
),
ranked AS (
    SELECT *, ROW_NUMBER() OVER (PARTITION BY season ORDER BY wickets DESC) AS rn
    FROM season_wkts
)
SELECT season, bowler, wickets FROM ranked WHERE rn = 1 ORDER BY season;

-- Q20. IPL champions: winner of every Final
SELECT season, winner AS champion,
       CASE WHEN winner = team1 THEN team2 ELSE team1 END AS runner_up,
       venue
FROM matches
WHERE stage = 'Final'
ORDER BY season;

-- Q21. Does the target size decide the chase? (bands of first-innings score)
SELECT CASE WHEN inn1_runs < 140 THEN '1. Under 140'
            WHEN inn1_runs < 160 THEN '2. 140-159'
            WHEN inn1_runs < 180 THEN '3. 160-179'
            WHEN inn1_runs < 200 THEN '4. 180-199'
            ELSE '5. 200+' END AS target_band,
       COUNT(*) AS matches,
       ROUND(100.0 * SUM(batting_first_won) / COUNT(*), 1) AS bat_first_win_pct,
       ROUND(100.0 - 100.0 * SUM(batting_first_won) / COUNT(*), 1) AS chase_win_pct
FROM matches
WHERE winner IS NOT NULL
GROUP BY target_band
ORDER BY target_band;

-- Q22. Closest finishes: won by 1 run or by 1 wicket (most recent first)
SELECT match_date, winner, win_margin, win_margin_type, team1, team2
FROM matches
WHERE (win_margin_type = 'runs' AND win_margin = 1)
   OR (win_margin_type = 'wickets' AND win_margin = 1)
ORDER BY match_date DESC
LIMIT 15;

-- Q23. How batters get out, by phase of the innings
SELECT CASE WHEN over_no <= 6 THEN '1. Powerplay'
            WHEN over_no <= 15 THEN '2. Middle'
            ELSE '3. Death' END AS phase,
       wicket_kind,
       COUNT(*) AS dismissals
FROM deliveries
WHERE is_super_over = 0 AND is_wicket = 1
GROUP BY phase, wicket_kind
HAVING dismissals >= 50
ORDER BY phase, dismissals DESC;

-- Q24. Biggest batter vs bowler rivalries (most dismissals, min 5)
SELECT batter, bowler,
       SUM(bowler_wicket) AS dismissals,
       SUM(runs_batter) AS runs_scored,
       SUM(CASE WHEN extra_type IS NULL OR extra_type NOT LIKE '%wides%' THEN 1 ELSE 0 END) AS balls
FROM deliveries
WHERE is_super_over = 0
GROUP BY batter, bowler
HAVING dismissals >= 5
ORDER BY dismissals DESC
LIMIT 10;

-- Q25. Boundary share of runs by team and era (JOIN: deliveries + matches)
SELECT d.batting_team AS team,
       ROUND(100.0 * SUM(CASE WHEN m.season <= 2015 THEN d.runs_batter * (d.is_four + d.is_six > 0) END) /
             SUM(CASE WHEN m.season <= 2015 THEN d.runs_batter END), 1) AS boundary_pct_2008_15,
       ROUND(100.0 * SUM(CASE WHEN m.season >= 2016 THEN d.runs_batter * (d.is_four + d.is_six > 0) END) /
             SUM(CASE WHEN m.season >= 2016 THEN d.runs_batter END), 1) AS boundary_pct_2016_25
FROM deliveries d
JOIN matches m ON m.match_id = d.match_id
WHERE d.is_super_over = 0
GROUP BY d.batting_team
HAVING SUM(CASE WHEN m.season <= 2015 THEN 1 END) > 0
   AND SUM(CASE WHEN m.season >= 2016 THEN 1 END) > 0
ORDER BY boundary_pct_2016_25 DESC;

-- Q26. Head-to-head record between the two most successful rivals: MI vs CSK
SELECT winner, COUNT(*) AS wins
FROM matches
WHERE ((team1 = 'Mumbai Indians' AND team2 = 'Chennai Super Kings')
    OR (team1 = 'Chennai Super Kings' AND team2 = 'Mumbai Indians'))
  AND winner IS NOT NULL
GROUP BY winner;
