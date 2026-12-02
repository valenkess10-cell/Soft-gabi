// Reglas compartidas sobre pedidos: métodos de pago, horarios de retiro y
// cómo se calcula el precio de cada línea del carrito. La app de Flutter
// (lib/utils/pedidos_util.dart) y las Cloud Functions (functions/lib/total.js)
// usan exactamente la misma lógica, así los totales siempre coinciden.

// ============ MÉTODOS DE PAGO ============
// En Firestore se guarda el id. Los pedidos viejos de la web guardaban la
// etiqueta ("Efectivo en caja", etc.), por eso existe normalizarMetodoPago.
export const metodosPago = [
  { id: 'transferencia', nombre: 'Transferencia', etiqueta: 'Transferencia bancaria' },
  { id: 'mercadopago', nombre: 'Mercado Pago', etiqueta: 'Mercado Pago' },
  { id: 'tarjeta', nombre: 'Tarjeta', etiqueta: 'Tarjeta en caja' },
  { id: 'efectivo', nombre: 'Efectivo', etiqueta: 'Efectivo en caja' },
  { id: 'creditos', nombre: 'Créditos', etiqueta: 'Créditos MiCantina' },
]

// Métodos que se cobran por la app (el servidor confirma el pago).
export const metodosConPagoOnline = ['mercadopago', 'creditos']

// Montos sugeridos para cargar créditos (la carga va de $500 a $100.000).
export const CARGAS_SUGERIDAS = [1000, 2000, 5000, 10000]
export const CARGA_MINIMA = 500
export const CARGA_MAXIMA = 100000

export function normalizarMetodoPago(valor) {
  const v = String(valor ?? '').toLowerCase()
  if (v.includes('mercado')) return 'mercadopago'
  if (v.includes('credit') || v.includes('crédit')) return 'creditos'
  if (v.includes('transf')) return 'transferencia'
  if (v.includes('tarjeta')) return 'tarjeta'
  return 'efectivo'
}

export function etiquetaMetodoPago(valor) {
  const id = normalizarMetodoPago(valor)
  return metodosPago.find((m) => m.id === id)?.etiqueta ?? 'Efectivo en caja'
}

// ============ HORARIO DE RETIRO ============
// Momentos en los que se puede retirar un pedido. Si cambian los horarios de
// los recreos, se cambian acá (y en horariosRetiro de pedidos_util.dart).
// `hasta` es cuándo termina el recreo: pasada esa hora ya no se ofrece.
// El almuerzo no tiene horario de fin, así que se ofrece siempre.
export const HORARIOS_RETIRO = [
  { nombre: '1er recreo', desde: '9:20', hasta: '9:35' },
  { nombre: '2do recreo', desde: '10:55', hasta: '11:10' },
  { nombre: '3er recreo', desde: '12:30', hasta: '12:40' },
  { nombre: 'Almuerzo', desde: null, hasta: null },
]

function _aMinutos(hmm) {
  const [h, m] = hmm.split(':').map(Number)
  return h * 60 + m
}

// Texto que se guarda en el pedido y se muestra: "1er recreo (9:20 a 9:35)".
export function etiquetaHorario(h) {
  return h.desde ? `${h.nombre} (${h.desde} a ${h.hasta})` : h.nombre
}

// Momentos de retiro que todavía se pueden elegir hoy (los recreos que ya
// terminaron no aparecen).
export function horariosDeRetiro(ahora = new Date()) {
  const minutos = ahora.getHours() * 60 + ahora.getMinutes()
  return HORARIOS_RETIRO.filter((h) => !h.hasta || minutos < _aMinutos(h.hasta)).map(etiquetaHorario)
}

// ============ LÍNEAS DEL CARRITO ============
// Dos líneas se juntan en una sola (sumando cantidad) solo si son el mismo
// producto/combo con exactamente las mismas opciones elegidas.
export function claveDeLinea(tipo, id, opciones = []) {
  const ids = opciones.map((o) => o.id).sort().join(',')
  return `${tipo}:${id}:${ids}`
}

export function precioUnitarioDeLinea(precioBase, opciones = []) {
  return precioBase + opciones.reduce((acc, o) => acc + (Number(o.precio) || 0), 0)
}

// Convierte una línea del carrito al formato que se guarda en el pedido.
export function lineaAItemDePedido(linea) {
  return {
    tipo: linea.tipo,
    id: linea.refId,
    nombre: linea.nombre,
    cantidad: linea.cantidad,
    precioUnitario: linea.precioUnitario,
    opciones: (linea.opciones ?? []).map((o) => ({ id: o.id, nombre: o.nombre, precio: Number(o.precio) || 0 })),
    nota: linea.nota?.trim() || null,
    detalle: linea.detalle ?? [],
  }
}

// Genera un id corto para las opciones que arma la vendedora.
export function nuevoIdCorto() {
  return Math.random().toString(36).slice(2, 10)
}
