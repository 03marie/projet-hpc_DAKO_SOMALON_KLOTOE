/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie C.2 — Synchronisation et réduction : somme des carrés calculée dans
 * la MÊME boucle que les carrés :   t[i] = t[i]*t[i];  total += t[i];
 *
 * Accumulateur 64 bits initialisé à 0. Le tableau de travail est recopié
 * depuis le tableau initial avant CHAQUE essai (recopie hors chronométrage).
 *
 * Modes :
 *   seq          référence séquentielle (T1)
 *   nosync       total partagé sans synchronisation  -> condition de concurrence
 *   private      private(total)      : copies locales NON initialisées
 *   firstprivate firstprivate(total) : copies locales initialisées à 0
 *   critical     #pragma omp critical            (correct, lent)
 *   atomic       #pragma omp atomic update       (correct)
 *   reduction    reduction(+:total)              (correct, rapide)
 *   tous         enchaîne tous les modes
 *
 * Usage : OMP_NUM_THREADS=4 ./c2_somme N [mode] [essais_nosync]
 */
#include <stdint.h>
#include <inttypes.h>
#include <string.h>
#include <omp.h>
#include "../commun.h"

#define GRAINE 42
#define MAX_THREADS 256

static int64_t attendu;      /* somme de référence calculée une fois */

/* ---------- Versions ---------- */

static int64_t somme_seq(int *t, long n)
{
    int64_t total = 0;
    for (long i = 0; i < n; i++) { t[i] = t[i] * t[i]; total += t[i]; }
    return total;
}

static int64_t somme_nosync(int *t, long n)
{
    int64_t total = 0;
    #pragma omp parallel for shared(total)
    for (long i = 0; i < n; i++) {
        t[i] = t[i] * t[i];
        total += t[i];                 /* lecture-modification-écriture NON atomique */
    }
    return total;
}

/* private : chaque thread a une copie NON initialisée de total. Pour ne pas
 * lire une valeur indéterminée, on initialise explicitement la copie à 0.
 * La variable d'origine n'est jamais modifiée -> reste à 0 après la région. */
static int64_t somme_private(int *t, long n, int64_t *partielles, int *nth)
{
    int64_t total = 0;
    #pragma omp parallel private(total)
    {
        total = 0;                     /* indispensable : copie privée non initialisée */
        #pragma omp for
        for (long i = 0; i < n; i++) { t[i] = t[i] * t[i]; total += t[i]; }
        int id = omp_get_thread_num();
        if (id < MAX_THREADS) partielles[id] = total;
        #pragma omp single
        *nth = omp_get_num_threads();
    }
    return total;                      /* valeur de la variable d'origine : 0 */
}

/* firstprivate : chaque copie est initialisée avec la valeur d'origine (0).
 * Les sommes partielles sont justes mais ne sont jamais recombinées. */
static int64_t somme_firstprivate(int *t, long n, int64_t *partielles, int *nth)
{
    int64_t total = 0;
    #pragma omp parallel firstprivate(total)
    {
        #pragma omp for
        for (long i = 0; i < n; i++) { t[i] = t[i] * t[i]; total += t[i]; }
        int id = omp_get_thread_num();
        if (id < MAX_THREADS) partielles[id] = total;
        #pragma omp single
        *nth = omp_get_num_threads();
    }
    return total;                      /* toujours 0 */
}

static int64_t somme_critical(int *t, long n)
{
    int64_t total = 0;
    #pragma omp parallel for
    for (long i = 0; i < n; i++) {
        t[i] = t[i] * t[i];
        #pragma omp critical
        total += t[i];
    }
    return total;
}

static int64_t somme_atomic(int *t, long n)
{
    int64_t total = 0;
    #pragma omp parallel for
    for (long i = 0; i < n; i++) {
        t[i] = t[i] * t[i];
        #pragma omp atomic update
        total += t[i];
    }
    return total;
}

static int64_t somme_reduction(int *t, long n)
{
    int64_t total = 0;
    #pragma omp parallel for reduction(+:total)
    for (long i = 0; i < n; i++) { t[i] = t[i] * t[i]; total += t[i]; }
    return total;
}

/* ---------- Programme principal ---------- */

int main(int argc, char **argv)
{
    if (argc < 2 || argc > 4) {
        fprintf(stderr, "Usage : %s N [seq|nosync|private|firstprivate|critical|atomic|reduction|tous] [essais]\n", argv[0]);
        return EXIT_FAILURE;
    }
    long n = lire_entier(argv[1], "N");
    const char *mode = argc >= 3 ? argv[2] : "tous";
    int essais = argc == 4 ? (int)lire_entier(argv[3], "essais") : 5;

    int *init = calloc((size_t)n, sizeof *init);
    int *t    = malloc((size_t)n * sizeof *t);
    if (!init || !t) { perror("malloc"); return EXIT_FAILURE; }
    srand(GRAINE);
    for (long i = 0; i < n; i++) init[i] = rand() % 101;

    memcpy(t, init, (size_t)n * sizeof *t);
    attendu = somme_seq(t, n);

    int nth = 0;
    #pragma omp parallel
    {
        #pragma omp single
        nth = omp_get_num_threads();
    }
    printf("[c2] N=%ld  threads=%d  somme attendue=%" PRId64 "\n", n, nth, attendu);

    int tous = strcmp(mode, "tous") == 0;
    #define ACTIF(m) (tous || strcmp(mode, m) == 0)
    double t0, t1;
    int64_t s;

    if (ACTIF("seq")) {
        memcpy(t, init, (size_t)n * sizeof *t);
        t0 = omp_get_wtime(); s = somme_seq(t, n); t1 = omp_get_wtime();
        afficher_resultat("C2", "seq", n, 1, 1, t1 - t0, s == attendu);
    }
    if (ACTIF("nosync")) {
        printf("[nosync] %d essais avec accumulateur partagé non protégé :\n", essais);
        int faux = 0;
        for (int e = 0; e < essais; e++) {
            memcpy(t, init, (size_t)n * sizeof *t);
            t0 = omp_get_wtime(); s = somme_nosync(t, n); t1 = omp_get_wtime();
            printf("   essai %d : %" PRId64 "  (écart %" PRId64 ")  %s\n", e + 1, s, s - attendu,
                   s == attendu ? "juste" : "FAUX");
            faux += (s != attendu);
            afficher_resultat("C2", "nosync", n, 1, nth, t1 - t0, s == attendu);
        }
        printf("[nosync] %d/%d essais faux%s\n", faux, essais,
               (faux == 0 && nth > 1) ? " (la course existe quand même : augmentez N ou les threads)" : "");
    }
    if (ACTIF("private") || ACTIF("firstprivate")) {
        const char *noms[2] = {"private", "firstprivate"};
        for (int v = 0; v < 2; v++) {
            if (!ACTIF(noms[v])) continue;
            int64_t part[MAX_THREADS] = {0};
            int nt = 0;
            memcpy(t, init, (size_t)n * sizeof *t);
            t0 = omp_get_wtime();
            s = v == 0 ? somme_private(t, n, part, &nt) : somme_firstprivate(t, n, part, &nt);
            t1 = omp_get_wtime();
            int64_t cumul = 0;
            printf("[%s] valeur de total après la région = %" PRId64 " (attendu %" PRId64 ")\n", noms[v], s, attendu);
            for (int k = 0; k < nt && k < MAX_THREADS; k++) {
                printf("   copie locale du thread %d : %" PRId64 "\n", k, part[k]);
                cumul += part[k];
            }
            printf("   somme des copies locales = %" PRId64 " -> les partielles sont justes mais jamais combinées\n", cumul);
            afficher_resultat("C2", noms[v], n, 1, nt, t1 - t0, s == attendu);
        }
    }
    if (ACTIF("critical")) {
        memcpy(t, init, (size_t)n * sizeof *t);
        t0 = omp_get_wtime(); s = somme_critical(t, n); t1 = omp_get_wtime();
        afficher_resultat("C2", "critical", n, 1, nth, t1 - t0, s == attendu);
    }
    if (ACTIF("atomic")) {
        memcpy(t, init, (size_t)n * sizeof *t);
        t0 = omp_get_wtime(); s = somme_atomic(t, n); t1 = omp_get_wtime();
        afficher_resultat("C2", "atomic", n, 1, nth, t1 - t0, s == attendu);
    }
    if (ACTIF("reduction")) {
        memcpy(t, init, (size_t)n * sizeof *t);
        t0 = omp_get_wtime(); s = somme_reduction(t, n); t1 = omp_get_wtime();
        afficher_resultat("C2", "reduction", n, 1, nth, t1 - t0, s == attendu);
    }

    free(init); free(t);
    return EXIT_SUCCESS;
}
