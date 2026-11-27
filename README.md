# IPL Cricket Analysis, 2008 to 2025

I wanted to find out which of the things people say about the IPL actually hold up in the data. Does the toss matter? Is chasing really easier? Has scoring gone up, and by how much? This project takes ball-by-ball data from raw CSV to SQL, statistical tests, and a win-probability model for run chases. A Power BI dashboard is the next stage.

The short version of what I found: the toss barely matters, chasing is only slightly favoured, and the size of the target decides most chases. Scoring jumped in 2024 and 2025, and that jump is also where my model is weakest.

![Win probability in the 2025 final](images/17_win_probability_example.png)

*The model's view of Punjab Kings' chase in the 2025 final. They lost by 6 runs.*

## Questions I set out to answer

1. Does winning the toss help?
2. Is choosing to field better than choosing to bat?
3. Is chasing better than defending, and has that changed over time?
4. Do venues behave differently?
5. Has scoring really gone up?
6. How much does the target size decide a chase?
7. Can I estimate a chasing team's chance of winning, ball by ball or over by over?

## The data

- Source: Kaggle "IPL Dataset", the input to [this notebook](https://www.kaggle.com/code/arbazkhan971/indian-premier-league-analysis-2008-2025) by arbazkhan971. The file is `IPL.csv`, one row per ball.
- 1,169 matches from 2008 to 2025, about 278,000 balls.
- 8 matches had no result. They are left out of every win percentage, which is why most counts say 1,161 and not 1,169.
- Cleaning: I merged renamed teams (Delhi Daredevils into Delhi Capitals, Kings XI Punjab into Punjab Kings, Royal Challengers Bangalore into Bengaluru), which left 15 teams. Venue names were written two or three different ways, so 59 names became 37 venues. Super over balls are flagged and kept out of batting and bowling stats.

## What I did

| Step | What | Tools |
|---|---|---|
| 1. Load | Built a SQLite database (`ipl.db`) with a `matches` table and a `deliveries` table, joined on `match_id` | Python, SQLite |
| 2. SQL analysis | 26 queries on teams, toss, venues, phases of the innings, batters and bowlers. See [`queries.sql`](queries.sql) and [my notes](IPL%20Analysis%20Part%203%20SQL%20Notes.pdf) | SQL |
| 3. EDA and stats | 15 charts and 7 groups of hypothesis tests, each with an effect size | pandas, scipy, seaborn |
| 4. Win-probability model | Compared 6 models, tuned them, tested on the two most recent seasons | scikit-learn, XGBoost |

## What the statistics say

Every test reports a p-value and an effect size, because with a thousand matches a tiny difference can be "significant" without being big.

- **The toss.** The toss winner won 597 of 1,161 matches, 51.4% (95% interval 48.5% to 54.3%, p = 0.35). That can't be told apart from a coin flip.
- **Bat or field.** Teams that chose to field won 54.2% of the time against 46.3% for teams that chose to bat (p = 0.013), but the effect is small (Cramér's V = 0.075). Captains don't choose at random, so I wouldn't say fielding causes winning.
- **Chasing.** Teams batting first won 46.0% of matches (p = 0.007), so chasing is slightly favoured. I found no trend across seasons (p = 0.29) and no difference between venues in how much they favour batting first (p = 0.73).
- **Team toss records.** Chennai won 61.4% of matches after winning the toss (p = 0.013), which looks special until you correct for testing nine teams at once (Bonferroni threshold 0.0056). It doesn't survive.
- **Venues.** First-innings scores do differ between venues (Kruskal-Wallis p = 0.025), even though win rates by batting order don't.
- **Scoring.** The average first-innings score went from 158.6 in 2008 to 2015 to 173.7 in 2016 to 2025 (Cohen's d = 0.47). In 2024 and 2025 it was 189.2 against 163.9 before (d = 0.79), a big jump.
- **Target size.** This is the strongest effect I found (Cramér's V = 0.42). Teams batting first won 17.8% of the time when they scored under 140 and 80.3% when they scored 200 or more.

![Bat-first win % by target size](images/11_target_vs_result.png)

A few things from the SQL work that I liked:

- Run rates by phase are about 7.96 in the powerplay, 7.87 in the middle and 10.02 at the death. The powerplay rate reached 9.47 in 2024 and 9.61 in 2025.
- 8 of the 10 highest team totals are from 2024 and 2025.
- Mumbai and Chennai have 5 titles each. Chennai have also been runners-up 5 times.
- Dhoni's death-over strike rate is 175.0, but he ranks 18th of 56 batters with 300 or more death balls. I expected him to be higher.

## The ML part: estimating a chase

### What the model does

After every over of a second innings, it estimates the chance that the chasing team wins. The inputs are the state of the chase: the target, runs needed, balls left, wickets in hand, current and required run rates, runs and wickets in the last three overs, and the venue's average first-innings score.

The dataset is 21,257 over-by-over snapshots from 1,124 matches. I left out ties, no-result matches and matches affected by the DLS method, because their targets aren't clean. I also dropped states where the chase was already decided (target reached, all out, or no balls left), since predicting those is trivial and would flatter every model.

### Keeping it honest

- **Split by time, not at random.** Snapshots from the same match are nearly identical, so a random split leaks answers from training into testing. I trained on 2008 to 2023 and held back 2024 and 2025 (140 matches) until the end.
- **Grouped cross-validation.** For choosing and tuning models I used 5-fold cross-validation where all snapshots from one match stay in the same fold.
- **No peeking at the future.** The venue average for each match uses only matches played before it, nudged toward the overall average when a venue has few past games.
- **I chose the final model before looking at the test set.**

### Results

I judged models mainly on log loss, because a win probability needs to be well calibrated, not just right more often than wrong. Lower is better. AUC and accuracy are there for reference.

| Model | CV log loss, default settings | CV log loss, tuned | Test log loss | Test AUC |
|---|---|---|---|---|
| Baseline (always predict the average win rate) | 0.6923 | n/a | 0.6956 | 0.5000 |
| Logistic regression, required run rate only | 0.5014 | n/a | 0.4416 | 0.8896 |
| **Logistic regression, all features (final)** | 0.4525 | 0.4525 | 0.4169 | 0.8912 |
| Random forest | 0.5278 | 0.4609 | 0.4178 | 0.8944 |
| Gradient boosting (scikit-learn) | 0.5408 | 0.4579 | 0.4189 | 0.8955 |
| XGBoost | 0.6744 | 0.4566 | 0.4159 | 0.8960 |

Tuning used randomised search with 15 trials per model, scored by log loss on the grouped folds. The tuned tree models in this table used a reduced feature set (explained below).

What I took from this:

- **The default tree models overfit badly.** Every match contributes about 20 near-identical rows, and features like the target and the venue average act as a fingerprint for a match. A tree can memorise "this target means the chasers lost". Their rankings were fine (AUC 0.81 to 0.84) but their probabilities were overconfident, and XGBoost's log loss was almost as bad as the baseline's.
- **Fixing it meant regularising and dropping the fingerprint features.** Tuning with stronger regularisation, and removing `target` and the venue average, brought all three tree models down to about 0.46 and improved every one of them.
- **A simple model matched the complex ones.** After tuning, the top five models were within about 0.008 log loss of each other in cross-validation, and on the test set all eight tuned models were within about 0.006. With only 140 test matches that gap is noise, which is why I picked the logistic regression: best cross-validated score, simplest, and it extrapolates smoothly into a higher-scoring era.
- **The extra features earn their place.** Required run rate alone scores 0.4416 on the test set against 0.4169 with all features. Its accuracy is actually a little higher (81.2% against 79.9%), so the gain is in better probabilities, not in picking more winners.

Final model on 2024 and 2025: log loss 0.417, AUC 0.891 (95% interval 0.846 to 0.929 from bootstrapping whole matches), accuracy 79.9% (74.7% to 84.5%).

It gets sharper as the chase goes on, which is the behaviour I wanted:

| Stage of the chase | Accuracy | AUC |
|---|---|---|
| Overs 0 to 5 | 75.1% | 0.856 |
| Overs 6 to 10 | 79.3% | 0.885 |
| Overs 11 to 15 | 81.5% | 0.913 |
| Overs 16 to 19 | 88.2% | 0.963 |

The early overs score well mostly because the target is already known, and target size is the strongest effect in the statistics above.

![Calibration on the test set](images/16_calibration_test.png)

### Where it goes wrong

On the test seasons the model slightly under-rates chasing teams: the average predicted chase-win probability is 0.456 against an actual rate of 0.489. The gap is mostly early in the chase (overs 0 to 5: predicted 0.40, actual 0.51).

I checked this by comparing predicted and actual chase-win rates at the start of the chase, split by first-innings total. For 2008 to 2023 they agree to within about 0.05 in every band. For 2024 and 2025 chasing teams did better than predicted in four of the five bands. In the 160 to 179 band the model said 52.5% and chasers won 82.8% (29 matches). Some of that is noise, since the bands are small, but the pattern is consistent.

My explanation is that the game moved. 41% of first innings in 2024 and 2025 reached 200 or more, against 12% in 2008 to 2023, and the model learned from earlier years that 200 is very hard to chase. I haven't proved this. The fix I'd try is to express the target relative to the current season's average instead of as a raw number.

### What drives the predictions

Permutation importance on the test set puts runs needed far ahead (0.62), followed by wickets in hand (0.15), required run rate (0.13) and balls left (0.10). The recent-momentum features and the venue average contribute almost nothing. Several of these inputs overlap, so I'd read this as "the state of the chase matters" more than as a strict ranking of single features.

![Feature importance](images/18_feature_importance.png)

## Dashboard (in progress)

A Power BI dashboard covering season and team trends, toss and chase analysis, and win-probability curves will be added next.

## Repository structure

```
IPL-Cricket-Analysis/
├── images/                              charts used in the notebooks and this README
├── load_db.py                           cleans IPL.csv and builds ipl.db
├── queries.sql                          the SQL analysis
├── IPL Analysis Part 3 SQL Notes.pdf    notes on the SQL work
├── results.pdf                          SQL query results
├── IPL_EDA_and_Stats.ipynb              charts and statistical tests
├── IPL_Win_Probability_Model.ipynb      model training and evaluation
├── final_model.joblib                   saved final model
├── chase_snapshots.csv                  over-by-over chase data
├── eda_test_results.csv                 statistical test results
├── model_*.csv                          model comparison and accuracy tables
├── requirements.txt
└── README.md
```

The raw data (`data/IPL.csv`) and the database (`ipl.db`) are not included because of their size.

## How to run it

1. Install the libraries: `pip install -r requirements.txt`
2. Download the dataset from the link above, create a `data` folder and put `IPL.csv` in it.
3. Build the database from the project folder: `python load_db.py`
4. Open the notebooks from the project folder, so that `ipl.db` and `images/` are found, and run them top to bottom: first `IPL_EDA_and_Stats.ipynb`, then `IPL_Win_Probability_Model.ipynb`.

## Limits and what I'd do next

- The model only looks at the state of the chase. It doesn't know who is batting or bowling, so it can't see that a star batter is at the crease.
- It covers second innings only. A first-innings score projection would be the natural companion.
- The test set is 140 matches, so the intervals are wide, and differences between the good models are not meaningful.
- Scoring jumped in 2024 and 2025. I suspect the Impact Player rule, introduced in 2023, is part of the reason, but I haven't tested it.
- Next: make the target relative to the season's average, and add the batting and bowling teams' strengths as inputs.

## Credits

Data: "IPL Dataset" on Kaggle, found through [arbazkhan971's notebook](https://www.kaggle.com/code/arbazkhan971/indian-premier-league-analysis-2008-2025). Built by Revelli Sai Ganesh.
