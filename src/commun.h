/*
 * Auteurs : DAKO Sèdjro, SOMALON Marie-Grégory, KLOTOE Michaël
 *           (IMSP, Master 2 TIC, projet HPC 2026-2027)
 *
 * commun.h — Utilitaires partagés par tous les programmes du projet HPC.
 *
 * Chaque programme termine par une (ou plusieurs) ligne(s) au format :
 *   RESULT partie=X version=Y N=... np=... threads=... temps=... correct=0|1
 * Les scripts de mesure (scripts/lib_commun.sh) filtrent ces lignes pour
 * remplir les fichiers CSV bruts de resultats/brut/.
 */
#ifndef COMMUN_H
#define COMMUN_H

#include <stdio.h>
#include <stdlib.h>
#include <errno.h>

/* Lecture robuste d'un entier long positif depuis la ligne de commande. */
static inline long lire_entier(const char *s, const char *nom)
{
    char *fin = NULL;
    errno = 0;
    long v = strtol(s, &fin, 10);
    if (errno != 0 || fin == s || *fin != '\0' || v <= 0) {
        fprintf(stderr, "Erreur : %s doit être un entier strictement positif (reçu « %s »)\n", nom, s);
        exit(EXIT_FAILURE);
    }
    return v;
}

/* Impression normalisée d'une ligne de résultat (lue par les scripts). */
static inline void afficher_resultat(const char *partie, const char *version,
                                     long n, int np, int threads,
                                     double temps, int correct)
{
    printf("RESULT partie=%s version=%s N=%ld np=%d threads=%d temps=%.9f correct=%d\n",
           partie, version, n, np, threads, temps, correct);
    fflush(stdout);
}

#endif /* COMMUN_H */
