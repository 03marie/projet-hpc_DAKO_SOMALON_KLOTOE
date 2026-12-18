/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie B.1 — Multiplication matricielle séquentielle C = A x B (référence T1).
 * Usage : ./matrice_seq N [complet]
 * Chronométrage : omp_get_wtime(), initialisation et vérification exclues.
 */
#include <omp.h>
#include "matrice_commun.h"

int main(int argc, char **argv)
{
    int complet;
    long n = lire_args_matrice(argc, argv, &complet);

    double *a = malloc((size_t)(n*n) * sizeof *a);
    double *b = malloc((size_t)(n*n) * sizeof *b);
    double *c = malloc((size_t)(n*n) * sizeof *c);
    if (!a || !b || !c) { perror("malloc"); return EXIT_FAILURE; }
    init_matrices(a, b, n);

    double t0 = omp_get_wtime();
    produit_lignes(a, b, c, n, n, 0);          /* 0 = pas de parallélisme */
    double t1 = omp_get_wtime();

    if (n <= 8) { afficher_matrice("A", a, n); afficher_matrice("B", b, n); afficher_matrice("C", c, n); }
    double err;
    int ok = verifier(a, b, c, n, complet, &err);
    printf("[seq] N=%ld  temps=%.6f s  erreur_max=%.3e  -> %s\n", n, t1 - t0, err, ok ? "OK" : "ERREUR");
    afficher_resultat("B", "seq", n, 1, 1, t1 - t0, ok);

    free(a); free(b); free(c);
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
