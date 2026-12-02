// Reglas compartidas sobre pedidos. Son las mismas que usa la web
// (vite-project/src/data/pedidos.js) y el servidor (functions/lib/total.js),
// así el total y los horarios coinciden en todas las plataformas.

import 'dart:math';

/// Los pedidos viejos de la web guardaban la etiqueta ("Efectivo en caja")
/// en vez del id ('efectivo'): esto los lleva siempre al id.
String normalizarMetodoPago(Object? valor) {
  final v = (valor ?? '').toString().toLowerCase();
  if (v.contains('mercado')) return 'mercadopago';
  if (v.contains('credit') || v.contains('crédit')) return 'creditos';
  if (v.contains('transf')) return 'transferencia';
  if (v.contains('tarjeta')) return 'tarjeta';
  return 'efectivo';
}

const metodosPagoIds = ['transferencia', 'mercadopago', 'tarjeta', 'efectivo', 'creditos'];

/// Métodos que se cobran por la app (el servidor confirma el pago).
const metodosConPagoOnline = {'mercadopago', 'creditos'};

/// Montos sugeridos para cargar créditos (la carga va de $500 a $100.000).
const cargasSugeridas = [1000, 2000, 5000, 10000];
const cargaMinima = 500;
const cargaMaxima = 100000;

String nombreMetodoPago(String id) => switch (id) {
      'transferencia' => 'Transferencia',
      'mercadopago' => 'Mercado Pago',
      'tarjeta' => 'Tarjeta',
      'creditos' => 'Créditos',
      _ => 'Efectivo',
    };

// ------------------------------------------------------- horario de retiro
/// Momentos en los que se puede retirar un pedido. Si cambian los horarios
/// de los recreos, se cambian acá (y en HORARIOS_RETIRO de la web).
/// `hasta` es cuándo termina el recreo: pasada esa hora ya no se ofrece.
/// El almuerzo no tiene horario de fin, así que se ofrece siempre.
const List<({String nombre, String? desde, String? hasta})> horariosRetiro = [
  (nombre: '1er recreo', desde: '9:20', hasta: '9:35'),
  (nombre: '2do recreo', desde: '10:55', hasta: '11:10'),
  (nombre: '3er recreo', desde: '12:30', hasta: '12:40'),
  (nombre: 'Almuerzo', desde: null, hasta: null),
];

int _aMinutos(String hmm) {
  final partes = hmm.split(':');
  return int.parse(partes[0]) * 60 + int.parse(partes[1]);
}

/// Texto que se guarda en el pedido y se muestra: "1er recreo (9:20 a 9:35)".
String etiquetaHorario(({String nombre, String? desde, String? hasta}) h) =>
    h.desde == null ? h.nombre : '${h.nombre} (${h.desde} a ${h.hasta})';

/// Momentos de retiro que todavía se pueden elegir hoy (los recreos que ya
/// terminaron no aparecen).
List<String> horariosDeRetiro(DateTime ahora) {
  final minutos = ahora.hour * 60 + ahora.minute;
  return [
    for (final h in horariosRetiro)
      if (h.hasta == null || minutos < _aMinutos(h.hasta!)) etiquetaHorario(h),
  ];
}

/// Id corto para las opciones que arma la vendedora.
String nuevoIdCorto() {
  const letras = 'abcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random();
  return List.generate(8, (_) => letras[r.nextInt(letras.length)]).join();
}
