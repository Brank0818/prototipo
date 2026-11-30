/* Pantalla de inicio de sesión (usuario de prueba predefinido). */
(function (App) {
  'use strict';

  const icon = App.icon;
  const esc = App.utils.escapeHtml;
  App.views = App.views || {};

  /* Ilustración: tarjeta oscura de saldo con gráfico lavanda luminoso, como las tarjetas de la referencia. */
  const ILLUSTRATION = `
    <svg class="login-art" viewBox="0 0 320 176" role="img" aria-label="Ilustración: tarjeta de saldo con gráfico">
      <defs>
        <linearGradient id="la-bg" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stop-color="#191921"/><stop offset="1" stop-color="#111117"/>
        </linearGradient>
        <linearGradient id="la-area" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stop-color="#b6a8ff" stop-opacity=".28"/><stop offset="1" stop-color="#b6a8ff" stop-opacity="0"/>
        </linearGradient>
        <filter id="la-glow" x="-20%" y="-50%" width="140%" height="200%">
          <feGaussianBlur stdDeviation="3.5" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge>
        </filter>
      </defs>
      <rect x="0.75" y="0.75" width="318.5" height="174.5" rx="20" fill="url(#la-bg)" stroke="#26262f" stroke-width="1.5"/>
      <rect x="18" y="18" width="32" height="32" rx="9" fill="#b6a8ff"/>
      <g fill="none" stroke="#15121f" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
        <path d="M31.5 25v-1.6c0-.5.4-.9.9-.9h3.2c.5 0 .9.4.9.9V25"/><rect x="27" y="25" width="14" height="19" rx="5"/><path d="M27 31.5h14"/>
      </g>
      <g font-family="Outfit, sans-serif">
        <text x="62" y="30" font-size="11" fill="#7f7f8c">Deuda de balones</text>
        <text x="62" y="46" font-size="15" fill="#f4f4f6">Balón 10 kg</text>
        <text x="18" y="84" font-size="11" fill="#7f7f8c">Saldo pendiente</text>
        <text x="18" y="118" font-size="34" font-weight="300" fill="#f4f4f6">S/ 1,328<tspan font-size="20" fill="#8c8c99">.00</tspan></text>
        <text x="36" y="144" font-size="12" fill="#3ecf6e">12.4% cobrado</text>
      </g>
      <circle cx="25" cy="140" r="6" fill="#3ecf6e"/>
      <path d="M22.4 140.2l1.8 1.8 3.4-3.6" fill="none" stroke="#0c0c11" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
      <circle cx="294" cy="34" r="14" fill="none" stroke="#2e2e39" stroke-width="1.5"/>
      <path d="M289.5 38.5l9-9M291 29.5h7.5V37" fill="none" stroke="#f4f4f6" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/>
      <path d="M150 140h170" stroke="#3b3b48" stroke-width="1.2" stroke-dasharray="3 4"/>
      <path d="M150 150c12 0 16-22 30-22s16 14 30 10 16-30 32-32 16 14 30 6 14-34 28-40V176H150z" fill="url(#la-area)"/>
      <path d="M150 150c12 0 16-22 30-22s16 14 30 10 16-30 32-32 16 14 30 6 14-34 28-40" fill="none" stroke="#b6a8ff" stroke-width="2.4" stroke-linecap="round" filter="url(#la-glow)"/>
      <circle cx="242" cy="106" r="4.5" fill="#0c0c11" stroke="#b6a8ff" stroke-width="2"/>
      <rect x="214" y="78" width="56" height="20" rx="7" fill="#1e1e27" stroke="#2e2e39"/>
      <text x="242" y="92" text-anchor="middle" font-family="Outfit, sans-serif" font-size="11" fill="#f4f4f6">+S/ 245</text>
    </svg>`;

  function render() {
    const user = App.seed.TEST_USER;
    return `
      <div class="login">
        <div class="login-rings" aria-hidden="true"></div>
        <div class="login-inner">
          <p class="nav-brand login-pill">
            <span class="brand-mark">${icon('cylinder')}</span>
            <span class="brand-text"><b>GLP Control</b><small>Deudas de clientes</small></span>
          </p>
          <h1 class="login-hello">¡Hola!</h1>
          <p class="login-sub">Control de deudas de dinero y balones</p>
          ${ILLUSTRATION}
          <form class="login-form" id="login-form" novalidate>
            <label class="field">
              <span class="field-label">Usuario</span>
              <span class="input-wrap">${icon('user')}<input class="input has-icon" name="username" autocomplete="username" value="${esc(user.username)}" required></span>
            </label>
            <label class="field">
              <span class="field-label">Contraseña</span>
              <span class="input-wrap">${icon('lock')}<input class="input has-icon" name="password" type="password" autocomplete="current-password" value="${esc(user.password)}" required></span>
            </label>
            ${App.ui.fieldError('')}
            <div class="login-foot">
              <p class="login-hint">Usuario de prueba<br><b>${esc(user.username)}</b> · <b>${esc(user.password)}</b></p>
              <button class="arrow-btn" type="submit"><span>Ingresar</span>${icon('arrowRight')}</button>
            </div>
          </form>
        </div>
      </div>`;
  }

  function mount(root) {
    const form = root.querySelector('#login-form');
    const error = form.querySelector('.field-error');
    form.addEventListener('submit', (e) => {
      e.preventDefault();
      const result = App.domain.login(form.username.value, form.password.value);
      if (!result.ok) {
        error.hidden = false;
        error.querySelector('span').textContent = result.message;
        form.password.classList.add('is-invalid');
        return;
      }
      App.ui.toast('Bienvenido, ' + result.user.name.split(' ')[0]);
      location.hash = '#/clientes';
    });
    form.addEventListener('input', () => {
      error.hidden = true;
      form.password.classList.remove('is-invalid');
    });
  }

  App.views.login = { public: true, chromeless: true, title: 'Ingresar', render, mount };
})(window.App);
