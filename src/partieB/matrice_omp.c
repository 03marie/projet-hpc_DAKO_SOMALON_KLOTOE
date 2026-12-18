/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * Partie B.2 — Version OpenMP : la boucle sur les lignes de C est partagée
 * entre les threads (#pragma omp parallel for dans produit_lignes()).
 * Nombre de threads : variable OMP_NUM_THREADS (pas de modification du code).
 *
 * Usage : OMP_NUM_THREADS=4 ./matrice_omp N [complet]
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

    int nth = 0;
    #pragma omp parallel
    {
        #pragma omp single
        nth = omp_get_num_threads();           /* nombre RÉEL de threads */
    }

    double t0 = omp_get_wtime();
    produit_lignes(a, b, c, n, n, 1);          /* 1 = boucle i parallèle */
    double t1 = omp_get_wtime();

    if (n <= 8) afficher_matrice("C", c, n);
    double err;
    int ok = verifier(a, b, c, n, complet, &err);
    printf("[omp] N=%ld threads=%d  temps=%.6f s  erreur_max=%.3e  -> %s\n",
           n, nth, t1 - t0, err, ok ? "OK" : "ERREUR");
    afficher_resultat("B", "omp", n, 1, nth, t1 - t0, ok);

    free(a); free(b); free(c);
    return ok ? EXIT_SUCCESS : EXIT_FAILURE;
}
