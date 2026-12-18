#!/usr/bin/env python3
# =============================================================================
#  07_analyser.py — Analyse des mesures brutes (resultats/brut/*.csv)
#
#  - ne garde que les mesures CORRECTES (correct=1) ; signale les autres ;
#  - médiane des REPETITIONS par configuration (partie, version, N, np, threads) ;
#  - T1 = médiane de la version séquentielle de la même partie et du même N ;
#  - p = np x threads (np inclut le master), S = T1/Tp, E = S/p x 100 % ;
#  - produit :
#      resultats/tableaux/synthese.csv           (toutes les configurations)
#      resultats/tableaux/tableau_resultats.md   (tableaux du sujet, par partie)
#      resultats/courbes/*.png                   (temps, accélération, efficacité)
#
#  Usage : python3 scripts/07_analyser.py
#  Dépendances : bibliothèque standard ; matplotlib optionnel (courbes).
# =============================================================================
import csv
import glob
import os
import statistics
from collections import defaultdict

RACINE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BRUT = os.path.join(RACINE, "resultats", "brut")
TAB = os.path.join(RACINE, "resultats", "tableaux")
COURBES = os.path.join(RACINE, "resultats", "courbes")
os.makedirs(TAB, exist_ok=True)
os.makedirs(COURBES, exist_ok=True)

# Palette catégorielle (ordre fixe : une version garde toujours sa couleur)
PALETTE = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"]
GRIS = "#9c9c9c"
TEXTE = "#3a3a3a"

LIBELLES = {
    "seq": "Séquentiel", "master_worker": "MPI Master/Worker", "scatterv_reduce": "MPI Scatterv/Reduce",
    "omp": "OpenMP", "mpi": "MPI", "hybride": "Hybride",
    "static": "schedule(static)", "critical": "critical", "atomic": "atomic", "reduction": "reduction",
}


def libelle(v):
    if v.startswith("dynamic_c"):
        return f"schedule(dynamic,{v[9:]})"
    return LIBELLES.get(v, v)


# ---------------------------------------------------------------- lecture
mesures = defaultdict(list)          # clé -> liste de temps corrects
surcharge = {}
incorrectes = defaultdict(int)
for f in sorted(glob.glob(os.path.join(BRUT, "*.csv"))):
    with open(f, newline="") as fh:
        for r in csv.DictReader(fh):
            try:
                cle = (r["partie"], r["version"], int(r["N"]), int(r["np"]), int(r["threads"]))
                t = float(r["temps"])
            except (KeyError, ValueError):
                continue
            if r["correct"] != "1":
                incorrectes[cle] += 1
                continue
            mesures[cle].append(t)
            surcharge[cle] = surcharge.get(cle, "non") if r.get("surcharge") != "oui" else "oui"

if not mesures:
    raise SystemExit("Aucune mesure correcte trouvée dans resultats/brut/ : lancez d'abord les scripts 03/04/05.")

# ---------------------------------------------------------------- synthèse
lignes = []
for cle, ts in mesures.items():
    partie, version, n, np_, th = cle
    med = statistics.median(ts)
    ref = mesures.get((partie, "seq", n, 1, 1))
    t1 = statistics.median(ref) if ref else None
    p = np_ * th
    s = t1 / med if (t1 and med > 0) else None
    e = s / p * 100 if s else None
    lignes.append(dict(partie=partie, version=version, N=n, np=np_, threads=th, p=p,
                       nb_mesures=len(ts), temps_median=med,
                       temps_min=min(ts), temps_max=max(ts),
                       T1=t1, S=s, E=e, surcharge=surcharge.get(cle, "non")))

ORDRE_V = ["seq", "master_worker", "scatterv_reduce", "omp", "mpi", "hybride",
           "static", "dynamic_c1", "dynamic_c1000", "critical", "atomic", "reduction"]
lignes.sort(key=lambda d: (d["partie"], d["N"],
                           ORDRE_V.index(d["version"]) if d["version"] in ORDRE_V else 99,
                           d["np"], d["threads"]))

with open(os.path.join(TAB, "synthese.csv"), "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=list(lignes[0].keys()))
    w.writeheader()
    for d in lignes:
        w.writerow({k: (f"{v:.6g}" if isinstance(v, float) else ("" if v is None else v)) for k, v in d.items()})

# ---------------------------------------------------------------- tableau Markdown
TITRES = {"A": "Partie A — Produit scalaire (MPI Master/Worker)",
          "B": "Partie B — Produit matriciel (séquentiel / MPI / OpenMP / hybride)",
          "C1": "Partie C.1 — Carrés : schedule(static) vs schedule(dynamic)",
          "C2": "Partie C.2 — Somme des carrés : critical / atomic / reduction"}


def fmt(x, nd=3):
    return "—" if x is None else f"{x:.{nd}f}"


with open(os.path.join(TAB, "tableau_resultats.md"), "w") as fh:
    fh.write("# Tableau de résultats\n\n")
    fh.write("Médiane de chaque configuration ; S = T1/Tp ; E = S/p × 100 % ; "
             "p = processus MPI (master inclus) × threads OpenMP. "
             "« ⚠ » = plus de processus/threads que de cœurs disponibles (surcharge).\n\n")
    for partie in sorted({d["partie"] for d in lignes}):
        fh.write(f"## {TITRES.get(partie, partie)}\n\n")
        fh.write("| Version | N | MPI | Threads | Temps (s) | S | E (%) | mesures |\n")
        fh.write("|---|---:|---:|---:|---:|---:|---:|---:|\n")
        for d in (x for x in lignes if x["partie"] == partie):
            alerte = " ⚠" if d["surcharge"] == "oui" else ""
            fh.write(f"| {libelle(d['version'])}{alerte} | {d['N']} | {d['np']} | {d['threads']} | "
                     f"{d['temps_median']:.4g} | {fmt(d['S'], 2)} | {fmt(d['E'], 1)} | {d['nb_mesures']} |\n")
        fh.write("\n")
    if incorrectes:
        fh.write("## Mesures écartées (résultat incorrect)\n\n")
        for (pa, v, n, np_, th), c in sorted(incorrectes.items()):
            fh.write(f"- {pa} {libelle(v)} N={n} np={np_} threads={th} : {c} mesure(s)\n")
print(f"Tableaux : {TAB}/synthese.csv et tableau_resultats.md ({len(lignes)} configurations)")
if incorrectes:
    print(f"ATTENTION : {sum(incorrectes.values())} mesure(s) incorrecte(s) écartée(s) — voir le tableau.")

# ---------------------------------------------------------------- courbes
try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
except ImportError:
    raise SystemExit("matplotlib absent : courbes non générées (sudo apt install python3-matplotlib)")

plt.rcParams.update({
    "axes.edgecolor": GRIS, "axes.labelcolor": TEXTE, "xtick.color": TEXTE, "ytick.color": TEXTE,
    "axes.grid": True, "grid.color": "#e6e6e6", "grid.linewidth": 0.8,
    "axes.spines.top": False, "axes.spines.right": False, "font.size": 10,
    "legend.frameon": False, "figure.dpi": 120,
})


def trio(series, titre, fichier, xlabel):
    """series : liste de (nom, [(p, temps, S, E), ...]) -> 3 panneaux temps / S / E."""
    series = [(n, sorted(pts)) for n, pts in series if pts]
    if not series:
        return
    fig, axes = plt.subplots(1, 3, figsize=(14, 4.2))
    pmax = max(p for _, pts in series for p, *_ in pts)
    for i, (nom, pts) in enumerate(series):
        c = PALETTE[i % len(PALETTE)]
        ps = [x[0] for x in pts]
        style = dict(color=c, linewidth=2, marker="o", markersize=6, label=nom)
        axes[0].plot(ps, [x[1] for x in pts], **style)
        axes[1].plot(ps, [x[2] for x in pts], **style)
        axes[2].plot(ps, [x[3] for x in pts], **style)
    axes[1].plot([1, pmax], [1, pmax], color=GRIS, linestyle="--", linewidth=1.2, label="idéal (S = p)")
    axes[2].axhline(100, color=GRIS, linestyle="--", linewidth=1.2, label="idéal (100 %)")
    axes[0].set_yscale("log")
    for ax, yl in zip(axes, ["Temps médian (s, échelle log)", "Accélération S", "Efficacité E (%)"]):
        ax.set_xlabel(xlabel)
        ax.set_ylabel(yl)
        ax.set_xticks(sorted({p for _, pts in series for p, *_ in pts}))
    axes[2].set_ylim(bottom=0)
    axes[2].legend(loc="upper left", bbox_to_anchor=(1.02, 1), fontsize=9)
    fig.suptitle(titre, color=TEXTE, fontsize=12)
    fig.tight_layout()
    fig.savefig(os.path.join(COURBES, fichier), bbox_inches="tight")
    plt.close(fig)
    print(f"Courbe : resultats/courbes/{fichier}")


def points(partie, version, n, filtre=lambda d: True):
    return [(d["p"], d["temps_median"], d["S"], d["E"]) for d in lignes
            if d["partie"] == partie and d["version"] == version and d["N"] == n
            and d["S"] is not None and filtre(d)]


tailles = lambda partie: sorted({d["N"] for d in lignes if d["partie"] == partie})

# Partie A : une figure par version, une courbe par N
for v in ("master_worker", "scatterv_reduce"):
    trio([(f"N = {n}", points("A", v, n)) for n in tailles("A")],
         f"Partie A — {libelle(v)}", f"A_{v}.png", "p = processus MPI (master inclus)")

# Partie B : une figure par N, une courbe par version (hybride à threads fixés par config)
for n in tailles("B"):
    series = [(libelle(v), points("B", v, n)) for v in ("omp", "mpi")]
    hyb = defaultdict(list)
    for d in lignes:
        if d["partie"] == "B" and d["version"] == "hybride" and d["N"] == n and d["S"]:
            hyb[d["p"]].append(d)
    # meilleure config hybride pour chaque p
    series.append(("Hybride (meilleure config.)",
                   [(p, min(ds, key=lambda x: x["temps_median"])["temps_median"],
                     min(ds, key=lambda x: x["temps_median"])["S"],
                     min(ds, key=lambda x: x["temps_median"])["E"]) for p, ds in hyb.items()]))
    trio(series, f"Partie B — N = {n}", f"B_N{n}.png", "p = processus × threads")

# Partie B : comparaison des configurations hybrides (barres groupées par N)
hyb_cfg = sorted({(d["np"], d["threads"]) for d in lignes if d["partie"] == "B" and d["version"] == "hybride"},
                 key=lambda c: (c[0] * c[1], c[0]))
if hyb_cfg:
    ns = tailles("B")
    fig, ax = plt.subplots(figsize=(9, 4.2))
    larg = 0.8 / len(hyb_cfg)
    for i, (pp, tt) in enumerate(hyb_cfg):
        vals = []
        for n in ns:
            d = next((x for x in lignes if x["partie"] == "B" and x["version"] == "hybride"
                      and x["N"] == n and x["np"] == pp and x["threads"] == tt), None)
            vals.append(d["S"] if d and d["S"] else 0)
        xs = [k + (i - (len(hyb_cfg) - 1) / 2) * larg for k in range(len(ns))]
        ax.bar(xs, vals, width=larg * 0.92, color=PALETTE[i % len(PALETTE)], label=f"{pp} proc. × {tt} threads")
    ax.set_xticks(range(len(ns)))
    ax.set_xticklabels([f"N = {n}" for n in ns])
    ax.set_ylabel("Accélération S")
    ax.grid(axis="x", visible=False)
    ax.legend(loc="upper left", fontsize=9)
    ax.set_title("Partie B — configurations hybrides MPI × OpenMP", color=TEXTE)
    fig.tight_layout()
    fig.savefig(os.path.join(COURBES, "B_hybride_configs.png"))
    plt.close(fig)
    print("Courbe : resultats/courbes/B_hybride_configs.png")

# Partie C1 : une figure par N, une courbe par politique
for n in tailles("C1"):
    vs = [v for v in ORDRE_V if v.startswith(("static", "dynamic"))] + \
         sorted({d["version"] for d in lignes if d["partie"] == "C1" and d["version"].startswith("dynamic")} -
                set(ORDRE_V))
    trio([(libelle(v), points("C1", v, n)) for v in vs], f"Partie C.1 — N = {n}", f"C1_N{n}.png", "threads OpenMP")

# Partie C2 : une figure par N, une courbe par méthode
for n in tailles("C2"):
    trio([(libelle(v), points("C2", v, n)) for v in ("critical", "atomic", "reduction")],
         f"Partie C.2 — N = {n}", f"C2_N{n}.png", "threads OpenMP")
