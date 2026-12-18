/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie A.1 — Produit scalaire séquentiel (version de référence).
 *
 *   S = somme_{i=0}^{N-1} A[i] * B[i]   avec A[i] = i + 1 et B[i] = 2
 *
 * Valeur attendue : S = 2 * N(N+1)/2 = N(N+1), ce qui permet de vérifier
 * le résultat sans recalcul. Les sommes et produits sont faits en 64 bits
 * (N(N+1) dépasse 2^31 dès N ≈ 46 341).
 *
 * Usage : ./ps_seq N
 * Chronométrage : omp_get_wtime() (protocole du sujet), initialisation exclue.
 */
#include <stdint.h>
#include <inttypes.h>
#include <omp.h>
#include "../commun.h"

int main(int argc, char **argv)
{
    if (argc != 2) {
        fprintf(stderr, "Usage : %s N\n", argv[0]);
        return EXIT_FAILURE;
    }
    long n = lire_entier(argv[1], "N");

    int *a = malloc((size_t)n * sizeof *a);
    int *b = malloc((size_t)n * sizeof *b);
    if (!a || !b) { perror("malloc"); return EXIT_FAILURE; }

    for (long i = 0; i < n; i++) { a[i] = (int)(i + 1); b[i] = 2; }

    double t0 = omp_get_wtime();
    int64_t s = 0;
    for (long i = 0; i < n; i++)
        s += (int64_t)a[i] * (int64_t)b[i];
    double t1 = omp_get_wtime();

    int64_t attendu = (int64_t)n * (int64_t)(n + 1);
    int ok = (s == attendu);
    printf("[seq] N=%ld  S=%" PRId64 "  attendu=%" PRId64 "  -> %s\n",
           n, s, attendu, ok ? "OK" : "ERREUR");
    afficher_resultat("A", "seq", n, 1, 1, t1 - t0, ok);

    free(a); free(b);
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
