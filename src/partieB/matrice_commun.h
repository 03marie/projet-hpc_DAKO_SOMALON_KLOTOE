/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * matrice_commun.h — Fonctions partagées par les 4 versions de C = A x B.
 *
 * Stockage : matrices carrées N x N de double, en ligne (row-major) dans un
 * tableau 1D : M[i][j] = M[i*N + j].
 *
 * Initialisation déterministe (identique dans toutes les versions) :
 *   A[i][j] = ((7i + 3j) mod 11) / 4 - 1      (valeurs dans [-1 ; 1.5])
 *   B[i][j] = ((5i + 2j) mod 13) / 8          (valeurs dans [0 ; 1.5])
 * Divisions par des puissances de 2 => valeurs exactement représentables.
 *
 * Noyau de calcul : boucles i-k-j (accès contigus à B et C, bon usage du cache).
 * Pour chaque C[i][j], les termes sont accumulés dans l'ordre k = 0..N-1 dans
 * TOUTES les versions : le partage du travail porte uniquement sur les lignes i,
 * donc l'ordre des opérations flottantes est le même qu'en séquentiel.
 *
 * Tolérance de vérification (justification) :
 *   borne classique de l'erreur d'arrondi d'un produit scalaire de longueur N :
 *     |C_calc - C_exact| <= gamma_N * sum_k |A[i][k]| |B[k][j]|,
 *     gamma_N = N u / (1 - N u),  u = DBL_EPSILON / 2.
 *   On compare au résultat de référence avec la borne (majorante) :
 *     |C - Cref| <= 2 * N * DBL_EPSILON * sum_k |A[i][k] B[k][j]|
 *   (les deux calculs sont chacun à moins de gamma_N du résultat exact).
 *   En pratique l'écart observé est 0 puisque l'ordre des opérations est
 *   identique, mais la tolérance reste valable si l'on change de compilateur,
 *   d'options (-ffast-math, FMA) ou d'ordre de boucles.
 */
#ifndef MATRICE_COMMUN_H
#define MATRICE_COMMUN_H

#include <math.h>
#include <float.h>
#include <string.h>
#include "../commun.h"

static inline void init_matrices(double *a, double *b, long n)
{
    for (long i = 0; i < n; i++)
        for (long j = 0; j < n; j++) {
            a[i*n + j] = (double)((7*i + 3*j) % 11) / 4.0 - 1.0;
            b[i*n + j] = (double)((5*i + 2*j) % 13) / 8.0;
        }
}

/* C(nl x n) = A(nl x n) * B(n x n). Si parallele != 0, boucle sur les lignes
 * partagée entre les threads OpenMP (sans effet si compilé sans -fopenmp). */
static inline void produit_lignes(const double *a, const double *b, double *c,
                                  long nl, long n, int parallele)
{
    (void)parallele;
    #pragma omp parallel for schedule(static) if(parallele)
    for (long i = 0; i < nl; i++) {
        double *ci = c + i*n;
        for (long j = 0; j < n; j++) ci[j] = 0.0;
        for (long k = 0; k < n; k++) {
            const double aik = a[i*n + k];
            const double *bk = b + k*n;
            for (long j = 0; j < n; j++)
                ci[j] += aik * bk[j];
        }
    }
}

/* Référence pour un élément (même ordre k croissant) + somme des |termes|. */
static inline double element_ref(const double *a, const double *b, long n,
                                 long i, long j, double *somme_abs)
{
    double s = 0.0, sa = 0.0;
    for (long k = 0; k < n; k++) {
        double t = a[i*n + k] * b[k*n + j];
        s += t;
        sa += fabs(t);
    }
    *somme_abs = sa;
    return s;
}

/* Vérifie C contre la référence séquentielle.
 * complet != 0 : tous les éléments (O(N^3), à réserver à la validation) ;
 * sinon : échantillon de 256 éléments répartis + les 4 coins (O(N)).
 * Retourne 1 si tout est dans la tolérance, 0 sinon. */
static inline int verifier(const double *a, const double *b, const double *c,
                           long n, int complet, double *err_max)
{
    double emax = 0.0;
    int ok = 1;
    long total = complet ? n*n : 260;
    for (long s = 0; s < total; s++) {
        long i, j;
        if (complet) { i = s / n; j = s % n; }
        else if (s < 4) { i = (s & 1) ? n-1 : 0; j = (s & 2) ? n-1 : 0; }
        else { i = (s * 37 + 11) % n; j = (s * 101 + 7) % n; }
        double sa, ref = element_ref(a, b, n, i, j, &sa);
        double err = fabs(c[i*n + j] - ref);
        double tol = 2.0 * (double)n * DBL_EPSILON * sa;
        if (err > emax) emax = err;
        if (err > tol) {
            if (ok) fprintf(stderr, "  Écart en C[%ld][%ld] : %.17g vs ref %.17g (tol %.3g)\n",
                            i, j, c[i*n+j], ref, tol);
            ok = 0;
        }
    }
    *err_max = emax;
    return ok;
}

static inline void afficher_matrice(const char *nom, const double *m, long n)
{
    printf("%s =\n", nom);
    for (long i = 0; i < n; i++) {
        for (long j = 0; j < n; j++) printf(" %9.4f", m[i*n + j]);
        printf("\n");
    }
}

/* Lit les arguments communs : N [complet] */
static inline long lire_args_matrice(int argc, char **argv, int *complet)
{
    if (argc < 2 || argc > 3) {
        fprintf(stderr, "Usage : %s N [complet]\n"
                        "  complet : vérifie tous les éléments (sinon échantillon)\n", argv[0]);
        exit(EXIT_FAILURE);
    }
    *complet = (argc == 3 && strcmp(argv[2], "complet") == 0);
    return lire_entier(argv[1], "N");
}

#endif /* MATRICE_COMMUN_H */
