"""Train the K-Means financial profile model:   python train_profile.py

Creates profile_model.joblib (used by profile_cluster.py).

There are no real SmartSpend users yet, so by default this makes FAKE users
from 6 spending habits I described by hand (ARCHETYPES below). K-Means then
finds the groups again and each group gets a name.
  -> The model is only as realistic as ARCHETYPES. Treat it as a starting point.

When you have real data, export one row per user-month to a CSV with the
columns  savings_rate,spend_rate,debt_rate,top_share  and run:
    python train_profile.py --csv real_months.csv
(The same model is used for Students and Working Adults.)
"""
import argparse

import joblib
import numpy as np
import pandas as pd
from sklearn.cluster import KMeans
from sklearn.metrics import adjusted_rand_score, silhouette_score
from sklearn.preprocessing import StandardScaler

from profile_cluster import FEATURES, MODEL_PATH

K = 6
rng = np.random.default_rng(42)

# name: (spend_rate mean, spend std, debt mean, debt std, top_share mean, top std)
# savings_rate is worked out from spend_rate (what is not spent can be saved).
ARCHETYPES = {
    "Super Saver":    (0.62, 0.06, 0.03, 0.02, 0.30, 0.06),
    "Balanced Saver": (0.78, 0.05, 0.06, 0.04, 0.33, 0.06),
    "Steady Spender": (0.89, 0.04, 0.07, 0.04, 0.38, 0.06),
    "Big Spender":    (0.99, 0.03, 0.08, 0.05, 0.52, 0.07),
    "Overspender":    (1.25, 0.12, 0.10, 0.06, 0.45, 0.08),
    "Debt-Heavy":     (0.85, 0.08, 0.40, 0.07, 0.35, 0.06),
}


def fake_users(n_each: int = 300) -> pd.DataFrame:
    rows = []
    for name, (e_m, e_s, d_m, d_s, t_m, t_s) in ARCHETYPES.items():
        e = np.clip(rng.normal(e_m, e_s, n_each), 0.2, 2)
        d = np.clip(rng.normal(d_m, d_s, n_each), 0, 1)
        t = np.clip(rng.normal(t_m, t_s, n_each), 0.1, 1)
        # savings = what is left, but some of it is not moved into savings
        s = np.clip((1 - e - d * 0.3) * rng.uniform(0.6, 1.0, n_each), 0, 1)
        rows.append(pd.DataFrame({"savings_rate": s, "spend_rate": e,
                                  "debt_rate": d, "top_share": t, "truth": name}))
    return pd.concat(rows, ignore_index=True)


def name_clusters(centers: pd.DataFrame) -> dict[int, str]:
    """Give each group one of the 6 labels the Flutter app already knows.
    centers: one row per cluster, in real units (not scaled)."""
    left = set(centers.index)
    names: dict[int, str] = {}

    def take(label, idx):
        names[int(idx)] = label
        left.discard(idx)

    take("Debt-Heavy", centers.loc[list(left), "debt_rate"].idxmax())
    take("Overspender", centers.loc[list(left), "spend_rate"].idxmax())
    take("Super Saver", centers.loc[list(left), "savings_rate"].idxmax())
    take("Big Spender", centers.loc[list(left), "savings_rate"].idxmin())
    a, b = sorted(left, key=lambda i: centers.loc[i, "savings_rate"], reverse=True)
    take("Balanced Saver", a)
    take("Steady Spender", b)
    return names


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--csv", help="real user-months (columns: " + ",".join(FEATURES) + ")")
    args = ap.parse_args()

    if args.csv:
        df = pd.read_csv(args.csv)[FEATURES].dropna()
        truth = None
        print(f"Using {len(df)} real user-months from {args.csv}")
    else:
        data = fake_users()
        df, truth = data[FEATURES], data["truth"]
        print(f"Using {len(df)} FAKE user-months ({len(ARCHETYPES)} habits x 300)")

    scaler = StandardScaler().fit(df.values)
    X = scaler.transform(df.values)
    km = KMeans(n_clusters=K, n_init=20, random_state=42).fit(X)

    centers = pd.DataFrame(scaler.inverse_transform(km.cluster_centers_), columns=FEATURES)
    names = name_clusters(centers)

    joblib.dump({"scaler": scaler, "kmeans": km, "names": names, "features": FEATURES},
                MODEL_PATH)

    print(f"\nSilhouette score: {silhouette_score(X, km.labels_):.2f}  (closer to 1 = cleaner groups)")
    if truth is not None:
        found = pd.Series(km.labels_).map(names)
        print(f"Matches my hand-made habits: {(found.values == truth.values).mean():.0%}  "
              f"(adjusted Rand {adjusted_rand_score(truth, found):.2f})")
    show = centers.round(2)
    show.insert(0, "label", [names[i] for i in show.index])
    print("\nWhat each group looks like (centre of the group):")
    print(show.sort_values("savings_rate", ascending=False).to_string(index=False))
    print(f"\nSaved -> {MODEL_PATH}")


if __name__ == "__main__":
    main()
