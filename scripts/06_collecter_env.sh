#!/usr/bin/env bash
# =============================================================================
#  06_collecter_env.sh — Environnement de test (point 1 du protocole de mesure)
#  Processeur, cœurs, mémoire, système, versions compilateurs/bibliothèques,
#  pour le master ET chaque nœud de calcul.
#  -> resultats/env/environnement.txt  (à citer dans le rapport)
# =============================================================================
set -uo pipefail
source "$(dirname "$0")/lib_commun.sh"
SORTIE="${RES}/env/environnement.txt"

decrire() {
cat <<'EOS'
echo "Hôte        : $(hostname)"
echo "Processeur  : $(LC_ALL=C lscpu | awk -F: '/Model name/ {gsub(/^ +/,"",$2); print $2; exit}')"
echo "Cœurs       : $(nproc) (sockets: $(LC_ALL=C lscpu | awk -F: '/Socket\(s\)/ {gsub(/ /,"",$2); print $2}'), threads/cœur: $(LC_ALL=C lscpu | awk -F: '/Thread\(s\) per core/ {gsub(/ /,"",$2); print $2}'))"
echo "Mémoire     : $(free -h | awk '/Mem:/ {print $2}')"
echo "Système     : $(. /etc/os-release; echo $PRETTY_NAME) — noyau $(uname -r)"
echo "Virtualisé  : $(systemd-detect-virt 2>/dev/null || echo inconnu)"
echo "GCC         : $(gcc --version 2>/dev/null | head -1)"
echo "OpenMPI     : $(mpirun --version 2>/dev/null | head -1)"
echo "libgomp     : $(ldconfig -p | grep -m1 libgomp | awk '{print $NF}')"
echo "SLURM       : $(sinfo --version 2>/dev/null || echo absent)"
echo "Paquets installés (rôle dans le cluster) :"
for p in openssh-server build-essential gcc make nfs-kernel-server nfs-common \
         openmpi-bin libopenmpi-dev munge libmunge-dev slurm-wlm slurmctld slurmd slurm-client \
         python3 python3-matplotlib; do
    v="$(dpkg-query -W -f='${Version}' "$p" 2>/dev/null)"
    [ -n "$v" ] && printf "  %-20s %s\n" "$p" "$v"
done
echo "Services actifs : $(for s in ssh nfs-kernel-server munge slurmctld slurmd; do systemctl is-active --quiet $s 2>/dev/null && printf '%s ' $s; done)"
EOS
}

{
    echo "# Environnement de test — $(date '+%F %T')"
    echo "# Options de compilation : $(cat "${RES}/env/options_compilation.txt" 2>/dev/null | head -1 || echo 'voir Makefile (-O2)')"
    echo
    echo "## ${MASTER}"
    bash -c "$(decrire)"
    for h in ${NOEUDS_CALCUL}; do
        echo; echo "## $h"
        timeout 20 ssh -o BatchMode=yes -o ConnectTimeout=5 "$h" "bash -s" <<< "$(decrire)" 2>/dev/null || echo "(injoignable)"
    done
    echo; echo "## Réseau"
    ip -o -4 addr show | awk '$2!="lo" {print "  " $2 " " $4}'
    echo; echo "## SLURM"
    timeout 10 sinfo -N -l 2>/dev/null || echo "(sinfo indisponible)"
} | tee "${SORTIE}"
# Copie des fichiers de configuration du cluster (reproductibilité)
CONF_DIR="${RES}/env/config_cluster"; mkdir -p "${CONF_DIR}"
for f in /etc/hosts /etc/exports /etc/slurm/slurm.conf "${HOSTFILE}" "${RACINE}/config.sh"; do
    [ -r "$f" ] && cp "$f" "${CONF_DIR}/$(basename "$f")"
done
for h in ${NOEUDS_CALCUL}; do
    timeout 10 ssh -o BatchMode=yes "$h" "grep -E '[[:space:]]/cluster[[:space:]]' /etc/fstab" > "${CONF_DIR}/fstab_$h.txt" 2>/dev/null
done
succes "Environnement enregistré dans ${SORTIE} (+ fichiers de configuration dans ${CONF_DIR})"
