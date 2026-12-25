/*
** Bouton qui replie ou déplie toutes les démonstrations de la note (les blocs
** <details class="preuve">). Il remplace <div id="preuves">, en haut de la
** page ; sans JavaScript, les démonstrations restent affichées.
*/
document.addEventListener('DOMContentLoaded', function () {
  'use strict';
  const FR = !document.documentElement.lang.startsWith('en');
  const preuves = [...document.querySelectorAll('details.preuve')];
  const bouton = document.createElement('button');
  bouton.type = 'button';
  bouton.className = 'preuves';

  // Une démonstration peut aussi être repliée seule : le bouton propose de
  // tout masquer tant qu'il en reste une d'ouverte.
  const ouvertes = () => preuves.some((p) => p.open);
  function libelle() {
    bouton.textContent = ouvertes()
      ? (FR ? 'Masquer les démonstrations' : 'Hide the proofs')
      : (FR ? 'Afficher les démonstrations' : 'Show the proofs');
  }
  bouton.addEventListener('click', () => {
    const ouvre = !ouvertes();
    preuves.forEach((p) => { p.open = ouvre; });
    libelle();
  });
  preuves.forEach((p) => p.addEventListener('toggle', libelle));

  libelle();
  document.getElementById('preuves').replaceWith(bouton);
});
