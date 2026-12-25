/*
** Grammaire highlight.js pour les fichiers .mod de Dynare. Elle n'existe pas
** dans highlight.js : ce fichier est propre au site (à conserver lors d'une
** mise à jour de highlight.js). Les listes de blocs, de commandes, de
** fonctions et de lois sont tirées du préprocesseur par
** tools/dynare-grammar.py, à relancer quand la syntaxe de Dynare change.
**
** publish.el charge ce fichier dans les notes qui contiennent un bloc
** #+begin_src dynare. Copyright © 2026 Stéphane Adjemian.
*/
hljs.registerLanguage('dynare', function (hljs) {
  // --- Listes engendrées par tools/dynare-grammar.py ---
  const BLOCS = 'conditional_forecast_paths deterministic_trends endval epilogue estimated_params estimated_params_bounds estimated_params_init estimated_params_remove filter_initial_state filter_tunes generate_irfs heteroskedastic_shocks histval homotopy_setup init2shocks initval irf_calibration matched_irfs matched_irfs_weights matched_moments model model_replace moment_calibration mshocks observation_trends occbin_constraints optim_weights osr_params_bounds pac_target_info perfect_foresight_controlled_paths priors ramsey_constraints shock_groups shock_paths shocks steady_state_model svar_identification verbatim';
  const COMMANDES = 'bvar_density bvar_forecast bvar_irf calib_smoother change_type check compilation_setup conditional_forecast data database discretionary_policy dsample dynasave dynatype estimation evaluate_planner_objective extended_path external_function forecast heterogeneity_compute_steady_state heterogeneity_dimension heterogeneity_load_steady_state heterogeneity_simulate heterogeneity_solve histval_file identification initial_condition_decomposition initval_file load_params_and_steady_state log_trend_var markov_switching method_of_moments model_comparison model_diagnostics model_info model_local_variable model_options model_remove ms_compute_mdd ms_compute_probabilities ms_estimation ms_forecast ms_irf ms_simulation ms_variance_decomposition occbin_graph occbin_setup occbin_solver occbin_write_regimes osr osr_params pac_model parameters perfect_foresight_setup perfect_foresight_solver perfect_foresight_with_expectation_errors_setup perfect_foresight_with_expectation_errors_solver planner_objective plot_conditional_forecast plot_shock_decomposition posterior_function predetermined_variables prior_function ramsey_model ramsey_policy realtime_shock_decomposition resid rplot save_params_and_steady_state sbvar sensitivity set_time shock_decomposition simul smoother2histval squeeze_shock_decomposition steady stoch_simul svar svar_global_identification_check trend_component_model trend_var var var_expectation_model var_model var_remove varexo varexo_det varobs write_latex_dynamic_model write_latex_original_model write_latex_static_model write_latex_steady_state_model';
  const FONCTIONS = 'abs acos acosh asin asinh atan atanh cbrt cos cosh diff erf erfc exp expectation ln log log10 max min normcdf normpdf pac_expectation pac_target_nonstationary sign sin sinh sqrt steady_state sum tan tanh var_expectation';
  const LOIS = 'beta_pdf gamma_pdf inv_gamma1_pdf inv_gamma2_pdf inv_gamma_pdf normal_pdf uniform_pdf weibull_pdf';
  // --- Fin des listes engendrées ---

  // Mots propres aux blocs, eux aussi en début d'instruction.
  const DANS_BLOCS = 'add corr dsge_prior_weight end endogenize exogenize multiply periods scales skew stderr values weights';
  // MATLAB, dans les blocs verbatim et entre les commandes de Dynare.
  const MATLAB = 'break case catch continue else elseif for function if otherwise return switch try while';

  const un = (mots) => '(?:' + mots.split(' ').join('|') + ')';
  const FIN = '(?![\\w.]|\\s*=(?!=))';

  const COMMENTAIRES = [
    hljs.C_BLOCK_COMMENT_MODE,
    hljs.COMMENT(/^[ \t]*%\{[ \t]*$/, /^[ \t]*%\}[ \t]*$/),
    hljs.COMMENT(/\/\/|%/, /$/)
  ];
  const CHAINES = [
    { scope: 'string', begin: /'/, end: /'/, illegal: /\n/ },
    { scope: 'string', begin: /"/, end: /"/, illegal: /\n/ },
    { scope: 'string', begin: /\$(?=[^$\n]*\$)/, end: /\$/ }        // nom TeX
  ];
  const NOMBRE = {
    scope: 'number',
    match: /\b\d{4}[YyAaQqSsHhMmWw]\d*\b|(?:\b\d+(?:\.\d*)?|\B\.\d+)(?:[eEdD][-+]?\d+)?/
  };
  const MACRO = [
    { scope: 'meta', begin: /^[ \t]*@#/, end: /$/, contains: [
      { match: /\\\n/ },
      { scope: 'string', begin: /"/, end: /"/ },
      hljs.COMMENT(/\/\//, /$/)
    ] },
    { scope: 'subst', begin: /@\{/, end: /\}/ }
  ];
  const LOI = {
    scope: 'type',
    match: new RegExp('\\b' + un(LOIS + ' ' + LOIS.toUpperCase()) + '\\b')
  };
  const LITTERAL = { scope: 'literal', match: /\b(?:inf|Inf|INF|nan|NaN|NAN|true|false)\b/ };
  const FONCTION = { scope: 'built_in', match: new RegExp('\\b' + un(FONCTIONS) + '(?=\\s*\\()') };
  // Apostrophe de transposition (MATLAB) : elle n'ouvre pas une chaîne.
  const TRANSPOSEE = { match: /[\w\])}]\.?'+/ };
  const COMMUN = [...COMMENTAIRES, ...MACRO, ...CHAINES, NOMBRE, LOI, LITTERAL, FONCTION];

  // Options, entre parenthèses ou entre crochets : « order=2 », « name='euler' ».
  const OPTION = { scope: 'attr', match: /\b[A-Za-z_]\w*(?=\s*=(?!=))/ };
  const PARENTHESES = { begin: /\(/, end: /\)/, contains: ['self', ...COMMUN] };
  const OPTIONS = { begin: /\(/, end: /\)/, contains: [OPTION, PARENTHESES, ...COMMUN] };
  const ETIQUETTE = {
    begin: /^[ \t]*\[(?=\s*[A-Za-z_]\w*\s*(?:=\s*['"]|[,\]]))/, end: /\]/,
    contains: [OPTION, ...COMMUN]
  };

  return {
    name: 'Dynare',
    aliases: ['mod'],
    contains: [
      ...COMMENTAIRES,
      ...MACRO,
      ETIQUETTE,
      // Blocs et commandes : colorés seulement en début d'instruction, car un
      // paramètre peut s'appeler « check » ou « data ».
      { begin: [/(?:^|;)[ \t]*/, new RegExp(un(BLOCS + ' ' + COMMANDES + ' ' + DANS_BLOCS + ' ' + MATLAB) + FIN)],
        beginScope: { 2: 'keyword' },
        // Les options suivent la commande : « stoch_simul(order=2) », « model(linear) ».
        starts: { end: /(?=[^\s(])|$/, contains: [OPTIONS] } },
      // « stderr e, … » et « corr e, u, … » hors du début de ligne.
      { scope: 'keyword', match: new RegExp('\\b(?:stderr|corr)\\b' + FIN) },
      // alpha.prior(shape=beta, mean=0.3)
      { begin: [/\./, /(?:prior|options|subsamples)(?=\s*\()/], beginScope: { 2: 'keyword' },
        starts: { end: /(?=[^\s(])|$/, contains: [OPTIONS] } },
      // var y (long_name='production');
      { ...OPTIONS, begin: /\((?=\s*[A-Za-z_]\w*\s*=(?!=))/ },
      TRANSPOSEE,
      ...COMMUN.slice(COMMENTAIRES.length + MACRO.length)
    ]
  };
});
