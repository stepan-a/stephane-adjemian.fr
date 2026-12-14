/* Formules en ligne plus larges que la colonne (sur téléphone) : MathJax ne
   coupe pas les formules en ligne, qui débordaient alors de la page et la
   faisaient glisser de côté. Chacune de ces formules devient un bloc en ligne
   qui défile horizontalement ; vertical-align la garde sur la ligne de base du
   texte (celle d'un bloc en ligne à défilement est son bord inférieur). Les
   autres formules ne sont pas touchées. Chargé par publish.el
   (sa/blog-wide-math). */
(function () {
  function contenu(bloc) {
    var s = getComputedStyle(bloc);
    return bloc.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight);
  }

  /* Un bloc en ligne autorise une coupure juste après lui : la ponctuation qui
     suit la formule passerait seule à la ligne. On l'attache à la formule. */
  function colle(f) {
    var suite = f.nextSibling;
    if (f.parentNode.classList.contains('formule-boite') || !suite || suite.nodeType !== 3) return;
    var m = suite.data.match(/^[.,;:!?)\]\u00a0\u202f]+/);
    if (!m) return;
    suite.data = suite.data.slice(m[0].length);
    var boite = document.createElement('span');
    boite.className = 'formule-boite';
    f.parentNode.insertBefore(boite, f);
    boite.appendChild(f);
    boite.appendChild(document.createTextNode(m[0]));
  }

  function ajuste() {
    var formules = document.querySelectorAll('mjx-container.MathJax:not([display="true"])');
    formules.forEach(function (f) {
      f.classList.remove('formule-large');
      f.style.verticalAlign = '';
    });
    formules.forEach(function (f) {
      var bloc = f.parentElement;
      while (bloc.parentElement && getComputedStyle(bloc).display.indexOf('inline') === 0) {
        bloc = bloc.parentElement;
      }
      var maths = f.querySelector('mjx-math');
      if (!maths || maths.getBoundingClientRect().width <= contenu(bloc) + 0.5) return;
      // Repère sur la ligne de base, dans la formule pour être sur la même
      // ligne qu'elle.
      var repere = document.createElement('span');
      repere.style.display = 'inline-block';
      f.style.whiteSpace = 'nowrap';
      f.insertBefore(repere, maths);
      var profondeur = maths.getBoundingClientRect().bottom - repere.getBoundingClientRect().bottom;
      repere.remove();
      f.style.whiteSpace = '';
      colle(f);
      f.classList.add('formule-large');
      f.style.verticalAlign = (-profondeur) + 'px';
    });
  }

  var attente;
  window.addEventListener('load', function () {
    if (!window.MathJax || !MathJax.startup || !MathJax.startup.promise) return;
    MathJax.startup.promise.then(function () { return document.fonts.ready; }).then(function () {
      ajuste();
      window.addEventListener('resize', function () {
        clearTimeout(attente);
        attente = setTimeout(ajuste, 150);
      });
    });
  });
})();
