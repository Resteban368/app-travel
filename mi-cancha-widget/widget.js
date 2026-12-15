// Mi Cancha: marcador de la plataforma (usuarios, negocios, planes, reservas). Datos de la API pública de estadísticas.
const URL = "https://app.micanchaapp.com/api/v1/widget/stats";
const FULL = { maxWidth: "infinity", maxHeight: "infinity" };
const system = ({ ground = { light: "#FFFFFF", dark: "#1F1F1F" }, well = { light: "#F4F4F4", dark: "#2C2C2C" }, ink = { light: "#1A1A1A", dark: "#EFEFEF" }, gray = { light: "#1A1A1AB3", dark: "#EFEFEFB3" }, accent = ink, muted = { light: "#1A1A1A9E", dark: "#EFEFEF8C" } } = {}) => {
  const t = (s, font, weight, o = {}) => Text(String(s), { font, weight, color: ink, lineLimit: 1, ...o });
  return { t, second: (s, font = 15, o = {}) => t(s, font, "regular", { color: gray, ...o }),
    root: { containerBackground: { linear: [ground, ground] }, tint: accent, color: ink, design: "rounded", lineGap: 3, padding: 4, ...FULL } }; };
const P = (light, dark) => ({ light, dark }), SOFT = "#FFFFFFB3", LIME = P("#BEF264", "#BEF264"), AMBER = P("#FBBF24", "#FBBF24"), PALE = "#FFFFFF38", LEFT = { maxWidth: "infinity", frameAlign: "leading" };
const { t, second, root } = system({ ground: P("#0B2A1C", "#07190F"), ink: "#FFFFFF", gray: SOFT, accent: LIME });

const up = (x, label) => (x > 0 ? "+" + x : "0") + " " + label;
const ball = s => Icon("soccer-ball", { font: s, style: "duotone", color: "#0B2A1C", fill: LIME });
const again = Button({ action: "refresh" }, Icon("arrow-clockwise", { label: "Actualizar", font: 17, style: "bold", width: 32, height: 32, frameAlign: "topTrailing", color: SOFT }));
const sep = h => Rectangle({ fill: "#FFFFFF2E", width: 1, height: h });
const fecha = (iso, ctx) => new Intl.DateTimeFormat(ctx.locale, { day: "numeric", month: "short", timeZone: ctx.timeZone }).format(new Date(iso));

// Una mitad del marcador: etiqueta, total, altas de hoy y de 7 días.
const half = (label, c) => VStack({ align: "leading", spacing: 4, ...LEFT }, second(label, 15), t(c.total, 28, "bold", { contentTransition: "numericText", accentable: true }),
  HStack({ spacing: 6 }, t(up(c.today, "hoy"), 15, "semibold", { color: c.today > 0 ? LIME : SOFT, fixedSize: true }), second(up(c.week, "7d"), 15, { fixedSize: true })));
// Últimos días: una fila por día con las altas de usuarios y de negocios.
const recent = (d, n, ctx) => VStack({ align: "leading", spacing: 4, ...LEFT }, second("Últimos días", 13, LEFT),
  d.series.slice(-n).reverse().map(s => HStack({ spacing: 8, ...LEFT }, second(new Intl.DateTimeFormat(ctx.locale, { weekday: "short", day: "numeric", timeZone: "UTC" }).format(new Date(s.date + "T12:00:00Z")), 13, { width: 56, frameAlign: "leading" }),
    t(up(s.users, "usuarios"), 13, "semibold", { color: s.users > 0 ? LIME : SOFT, width: 96, frameAlign: "leading" }), second(up(s.businesses, "negocios"), 13))));
const score = d => HStack({ spacing: 8, align: "top", maxWidth: "infinity" }, half("Usuarios", d.users), sep(70), half("Negocios", d.businesses));
// Una barra plana: la parte llena es la porción (pago de los planes, jugadores de los usuarios).
const bar = (share, w) => ZStack({ align: "leading", height: 8, width: w, clip: "capsule", label: "Proporción" }, Rectangle({ fill: PALE, width: w, height: 8 }), Rectangle({ fill: LIME, width: Math.max(8, w * share), height: 8 }));
const plans = (d, w) => { const b = d.businesses, all = b.paid + b.trial;
  return VStack({ align: "leading", spacing: 6, maxWidth: "infinity" }, HStack({ spacing: 8, align: "center" }, ball(17), t(b.paid + " pago", 13, "semibold"), t(b.trial + " prueba", 13, "semibold", { color: LIME }), t(d.reservationsToday + " reservas hoy", 13, "semibold")), bar(all > 0 ? b.paid / all : 0, w)); };

// Barras de 14 días: un día sin altas es un punto sobre la línea base.
const hist = (vals, w, h, color) => { const gap = 3, bw = (w - gap * (vals.length - 1)) / vals.length, max = Math.max(1, ...vals);
  return HStack({ spacing: gap, align: "bottom", height: h, label: "Altas de los últimos 14 días" }, vals.map((v, i) => Capsule({ fill: v > 0 ? color : PALE, width: bw, height: Math.max(bw, v / max * h), accentable: i === vals.length - 1 }))); };
const charts = (d, w, h) => { const cw = (w - 16) / 2;
  return VStack({ align: "leading", spacing: 4, maxWidth: "infinity" }, second("Altas · últimos 14 días", 13, LEFT),
    HStack({ spacing: 16, align: "bottom" }, [["usuarios", "users", LIME], ["negocios", "businesses", AMBER]].map(([name, key, c]) =>
      VStack({ align: "leading", spacing: 4, width: cw }, hist(d.series.map(s => s[key] || 0), cw, h, c), second(name, 13))))); };
const expiring = (d, k) => { const b = d.businesses, names = (b.expiringNames || []).slice(0, k), extra = b.expiringSoon - names.length;
  return VStack({ align: "leading", spacing: 4, ...LEFT }, t(b.expiringSoon > 0 ? "Vencen en 3 días · " + b.expiringSoon : "Nada vence en 3 días", 15, "semibold", { color: b.expiringSoon > 0 ? AMBER : LIME }),
    names.map(x => second("• " + x, 13)), extra > 0 ? second("• +" + extra + " más", 13) : null); };
const last = (d, ctx, lines) => { const lb = d.lastBusiness; if (!lb) return null;
  return VStack({ align: "leading", spacing: 4, ...LEFT }, second("Último negocio · " + fecha(lb.createdAt, ctx), 13), t(lb.name + (lb.city ? " · " + lb.city : ""), 15, "semibold", { lineLimit: lines })); };
const roles = (d, w) => { const u = d.users, all = u.players + u.owners;
  return VStack({ align: "leading", spacing: 6, maxWidth: "infinity" }, second("Jugadores " + u.players + " · Dueños " + u.owners, 13, LEFT), bar(all > 0 ? u.players / all : 0, w)); };

widget = {
  layout: 2,
  initialState: { d: null }, refreshMinutes: 15,
  async load(ctx) {
    const r = await fetch(URL);
    if (!r.ok) throw new Error("HTTP " + r.status + " for stats: " + (await r.text()).slice(0, 200));
    const d = await r.json();
    if (!d || !d.users || !d.businesses || !Array.isArray(d.series)) throw new Error("bad shape for stats");
    // Se guarda solo lo que se dibuja: 14 días y 3 nombres.
    ctx.state.d = { ...d, series: d.series.slice(-14), businesses: { ...d.businesses, expiringNames: (d.businesses.expiringNames || []).slice(0, 3) } };
  },
  leftOut: { small: ["refresh"] },
  actions: { async refresh(ctx) { await widget.load(ctx); } },
  extraWide: ctx => widget.render(ctx),
  lockScreen: {
    circular: ctx => { const d = ctx.state.d; return VStack({ spacing: 0 }, Icon("soccer-ball", { font: 17 }), Text(d ? up(d.users.today, "").trim() : "–", { font: 15, weight: "semibold", lineLimit: 1, minScale: 0.6 })); },
    rectangular: ctx => { const d = ctx.state.d; return VStack({ align: "leading", spacing: 0, maxWidth: "infinity", frameAlign: "leading" }, Text("Mi Cancha", { font: 15, weight: "semibold", lineLimit: 1 }),
      Text(d ? d.users.total + " usuarios · " + up(d.users.today, "hoy") : "Cargando", { font: 15, lineLimit: 1, minScale: 0.6 }), Text(d ? d.reservationsToday + " reservas hoy" : "", { font: 15, lineLimit: 1, minScale: 0.6 })); },
    inline: ctx => Text(ctx.state.d ? up(ctx.state.d.users.today, "usuarios hoy") : "Mi Cancha", { lineLimit: 1 }),
  },
  render(ctx) {
    const d = ctx.state.d, f = ctx.family, W = ctx.width - 40, col = { align: "leading", spacing: 10, ...FULL, frameAlign: "topLeading" }, shell = body => ZStack({ ...root, align: "topTrailing" }, body, again);
    if (!d) return VStack({ ...root, align: "center", spacing: 12 }, ball(40), t(ctx.loadError ? "Sin conexión" : "Cargando datos", 17, "semibold"));
    if (f === "small") return VStack({ ...root, align: "leading", spacing: 4, frameAlign: "topLeading" }, HStack({ spacing: 6, align: "center" }, ball(17), second("Usuarios", 15)),
      t(d.users.total, 34, "bold", { contentTransition: "numericText", accentable: true }), t(up(d.users.today, "hoy"), 15, "semibold", { color: d.users.today > 0 ? LIME : SOFT }), second(d.businesses.total + " negocios", 15));
    if (f === "medium") return shell(VStack({ ...col, spacing: 0 }, score(d), Spacer({ minLength: 0 }), plans(d, W)));
    if (f === "extraWide") { const cw = (W - 32) / 2;
      return shell(HStack({ spacing: 32, align: "top", ...FULL }, VStack({ ...col, width: cw, maxWidth: undefined }, score(d), plans(d, cw), expiring(d, 3), roles(d, cw)),
        VStack({ ...col, width: cw, maxWidth: undefined }, charts(d, cw, 80), last(d, ctx, 1), recent(d, 5, ctx)))); }
    const xl = f === "extraLarge";
    return shell(VStack(col, score(d), plans(d, W), charts(d, W, xl ? 70 : 44), expiring(d, xl ? 3 : 2), last(d, ctx, 1), xl ? recent(d, 5, ctx) : null, xl ? roles(d, W) : null, Spacer({ minLength: 0 })));
  },
};
