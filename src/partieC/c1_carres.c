/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie C.1 — Parallélisation d'une boucle simple avec OpenMP.
 *
 * 1. Tableau de N entiers pseudo-aléatoires dans [0 ; 100], graine fixe (42).
 * 2. carres_*() calcule le carré de chaque élément (tableau de sortie séparé,
 *    le tableau initial reste intact pour chaque essai).
 * 3. Boucle parallélisée avec « omp parallel for » ; le nombre RÉEL de threads
 *    est affiché depuis une région parallèle.
 * 4. Nombre de threads choisi par OMP_NUM_THREADS (aucune modification du code).
 * 5. Comparaison schedule(static) / schedule(dynamic[,chunk]).
 *
 * Usage : OMP_NUM_THREADS=4 ./c1_carres N [seq|static|dynamic|tous] [chunk_dynamic]
 *         (par défaut : tous, chunk = 1 comme le défaut OpenMP de dynamic)
 */
#include <string.h>
#include <omp.h>
#include "../commun.h"

#define GRAINE 42

static void carres_seq(const int *t, int *r, long n)
{
    for (long i = 0; i < n; i++) r[i] = t[i] * t[i];
}

static void carres_static(const int *t, int *r, long n)
{
    #pragma omp parallel for schedule(static)
    for (long i = 0; i < n; i++) r[i] = t[i] * t[i];
}

static void carres_dynamic(const int *t, int *r, long n, int chunk)
{
    #pragma omp parallel for schedule(dynamic, chunk)
    for (long i = 0; i < n; i++) r[i] = t[i] * t[i];
}

static int verifier(const int *t, const int *r, long n)
{
    for (long i = 0; i < n; i++) if (r[i] != t[i] * t[i]) return 0;
    return 1;
}

int main(int argc, char **argv)
{
    if (argc < 2 || argc > 4) {
        fprintf(stderr, "Usage : %s N [seq|static|dynamic|tous] [chunk]\n", argv[0]);
        return EXIT_FAILURE;
    }
    long n = lire_entier(argv[1], "N");
    const char *mode = argc >= 3 ? argv[2] : "tous";
    int chunk = argc == 4 ? (int)lire_entier(argv[3], "chunk") : 1;

    int *t = malloc((size_t)n * sizeof *t);
    int *r = malloc((size_t)n * sizeof *r);
    if (!t || !r) { perror("malloc"); return EXIT_FAILURE; }
    srand(GRAINE);
    for (long i = 0; i < n; i++) t[i] = rand() % 101;

    /* Nombre réel de threads, lu DANS une région parallèle */
    int nth = 0;
    #pragma omp parallel
    {
        #pragma omp single
        {
            nth = omp_get_num_threads();
            printf("[c1] région parallèle : %d thread(s) actif(s) (OMP_NUM_THREADS=%s)\n",
                   nth, getenv("OMP_NUM_THREADS") ? getenv("OMP_NUM_THREADS") : "non défini");
        }
    }

    int tous = strcmp(mode, "tous") == 0, ok_global = 1;
    double t0, t1;
    char version[32];

    if (tous || strcmp(mode, "seq") == 0) {
        memset(r, 0, (size_t)n * sizeof *r);
        t0 = omp_get_wtime(); carres_seq(t, r, n); t1 = omp_get_wtime();
        int ok = verifier(t, r, n); ok_global &= ok;
        afficher_resultat("C1", "seq", n, 1, 1, t1 - t0, ok);
    }
    if (tous || strcmp(mode, "static") == 0) {
        memset(r, 0, (size_t)n * sizeof *r);
        t0 = omp_get_wtime(); carres_static(t, r, n); t1 = omp_get_wtime();
        int ok = verifier(t, r, n); ok_global &= ok;
        afficher_resultat("C1", "static", n, 1, nth, t1 - t0, ok);
    }
    if (tous || strcmp(mode, "dynamic") == 0) {
        memset(r, 0, (size_t)n * sizeof *r);
        t0 = omp_get_wtime(); carres_dynamic(t, r, n, chunk); t1 = omp_get_wtime();
        int ok = verifier(t, r, n); ok_global &= ok;
        snprintf(version, sizeof version, "dynamic_c%d", chunk);
        afficher_resultat("C1", version, n, 1, nth, t1 - t0, ok);
    }

    free(t); free(r);
    return ok_global ? EXIT_SUCCESS : EXIT_FAILURE;
}
