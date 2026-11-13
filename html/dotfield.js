/**
 * Interactive DotField Canvas Background Engine
 * Recreates @react-bits/DotField with requested parameters:
 * - dotRadius: 1.5
 * - dotSpacing: 14
 * - cursorRadius: 500
 * - cursorForce: 0.1
 * - bulgeOnly: true
 * - bulgeStrength: 67
 * - glowRadius: 160
 * - sparkle: false
 * - waveAmplitude: 0
 * - gradientFrom: "rgba(168, 85, 247, 0.35)"
 * - gradientTo: "rgba(180, 151, 207, 0.25)"
 * - glowColor: "#120F17"
 */

class DotField {
  constructor(canvas, options = {}) {
    this.canvas = canvas;
    this.ctx = canvas.getContext('2d');

    this.dotRadius = options.dotRadius ?? 1.5;
    this.dotSpacing = options.dotSpacing ?? 14;
    this.cursorRadius = options.cursorRadius ?? 500;
    this.cursorForce = options.cursorForce ?? 0.1;
    this.bulgeOnly = options.bulgeOnly ?? true;
    this.bulgeStrength = options.bulgeStrength ?? 67;
    this.glowRadius = options.glowRadius ?? 160;
    this.sparkle = options.sparkle ?? false;
    this.waveAmplitude = options.waveAmplitude ?? 0;
    this.gradientFrom = options.gradientFrom ?? 'rgba(168, 85, 247, 0.35)';
    this.gradientTo = options.gradientTo ?? 'rgba(180, 151, 207, 0.25)';
    this.glowColor = options.glowColor ?? '#120F17';

    this.mouseX = -1000;
    this.mouseY = -1000;
    this.targetMouseX = -1000;
    this.targetMouseY = -1000;

    this.animationFrameId = null;
    this.init();
  }

  init() {
    this.resize();
    window.addEventListener('resize', () => this.resize());
    window.addEventListener('mousemove', (e) => this.onMouseMove(e));

    this.render();
  }

  resize() {
    if (!this.canvas) return;
    const parent = this.canvas.parentElement || document.body;
    const rect = parent.getBoundingClientRect();
    this.width = rect.width || window.innerWidth;
    this.height = rect.height || window.innerHeight;

    const dpr = window.devicePixelRatio || 1;
    this.canvas.width = this.width * dpr;
    this.canvas.height = this.height * dpr;
    this.ctx.scale(dpr, dpr);
  }

  onMouseMove(e) {
    if (!this.canvas) return;
    const rect = this.canvas.getBoundingClientRect();
    this.targetMouseX = e.clientX - rect.left;
    this.targetMouseY = e.clientY - rect.top;
  }

  render() {
    if (!this.canvas || !this.ctx) return;

    // Interpolate mouse coordinates smoothly
    this.mouseX += (this.targetMouseX - this.mouseX) * 0.15;
    this.mouseY += (this.targetMouseY - this.mouseY) * 0.15;

    const ctx = this.ctx;
    const w = this.width;
    const h = this.height;

    ctx.clearRect(0, 0, w, h);

    // 1. Draw Glow Background under cursor
    if (this.glowRadius > 0 && this.mouseX > -500) {
      const glowGrad = ctx.createRadialGradient(
        this.mouseX, this.mouseY, 0,
        this.mouseX, this.mouseY, this.glowRadius
      );
      glowGrad.addColorStop(0, 'rgba(168, 85, 247, 0.28)');
      glowGrad.addColorStop(0.4, 'rgba(18, 15, 23, 0.65)');
      glowGrad.addColorStop(1, 'rgba(0, 0, 0, 0)');

      ctx.fillStyle = glowGrad;
      ctx.fillRect(0, 0, w, h);
    }

    // 2. Draw Dot Grid with Bulge Physics
    const cols = Math.ceil(w / this.dotSpacing) + 1;
    const rows = Math.ceil(h / this.dotSpacing) + 1;

    // Linear diagonal gradient for dots
    const dotGrad = ctx.createLinearGradient(0, 0, w, h);
    dotGrad.addColorStop(0, this.gradientFrom);
    dotGrad.addColorStop(1, this.gradientTo);
    ctx.fillStyle = dotGrad;

    ctx.beginPath();

    for (let i = 0; i < cols; i++) {
      for (let j = 0; j < rows; j++) {
        const baseX = i * this.dotSpacing;
        const baseY = j * this.dotSpacing;

        const dx = this.mouseX - baseX;
        const dy = this.mouseY - baseY;
        const dist = Math.sqrt(dx * dx + dy * dy);

        let renderX = baseX;
        let renderY = baseY;

        if (dist < this.cursorRadius && dist > 0) {
          const normDist = 1 - (dist / this.cursorRadius);
          const influence = normDist * normDist;
          const displacement = influence * this.bulgeStrength * this.cursorForce * 6;
          const angle = Math.atan2(dy, dx);

          // Bulge effect pushes dots away from cursor
          renderX = baseX - Math.cos(angle) * displacement;
          renderY = baseY - Math.sin(angle) * displacement;
        }

        ctx.moveTo(renderX + this.dotRadius, renderY);
        ctx.arc(renderX, renderY, this.dotRadius, 0, Math.PI * 2);
      }
    }

    ctx.fill();

    this.animationFrameId = requestAnimationFrame(() => this.render());
  }

  destroy() {
    if (this.animationFrameId) {
      cancelAnimationFrame(this.animationFrameId);
    }
  }
}

function initDotFields() {
  const tabletCanvas = document.getElementById('tabletDotField');
  if (tabletCanvas && !tabletCanvas._dotFieldInstance) {
    tabletCanvas._dotFieldInstance = new DotField(tabletCanvas, {
      dotRadius: 1.5,
      dotSpacing: 14,
      cursorRadius: 500,
      cursorForce: 0.1,
      bulgeOnly: true,
      bulgeStrength: 67,
      glowRadius: 160,
      sparkle: false,
      waveAmplitude: 0,
      gradientFrom: "rgba(168, 85, 247, 0.35)",
      gradientTo: "rgba(180, 151, 207, 0.25)",
      glowColor: "#120F17"
    });
  }

  const quickCanvas = document.getElementById('quickDotField');
  if (quickCanvas && !quickCanvas._dotFieldInstance) {
    quickCanvas._dotFieldInstance = new DotField(quickCanvas, {
      dotRadius: 1.5,
      dotSpacing: 14,
      cursorRadius: 500,
      cursorForce: 0.1,
      bulgeOnly: true,
      bulgeStrength: 67,
      glowRadius: 160,
      sparkle: false,
      waveAmplitude: 0,
      gradientFrom: "rgba(168, 85, 247, 0.35)",
      gradientTo: "rgba(180, 151, 207, 0.25)",
      glowColor: "#120F17"
    });
  }
}

if (document.readyState === 'loading') {
  document.addEventListener('DOMContentLoaded', initDotFields);
} else {
  initDotFields();
}
