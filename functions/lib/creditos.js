// Reglas de los créditos (la "plata de la app" de cada alumno). Están acá,
// separadas de index.js, para poder probarlas sin Firebase.

const CARGA_MINIMA = 500
const CARGA_MAXIMA = 100000

class ErrorDeCreditos extends Error {}

// Monto de una carga: entero en pesos, entre el mínimo y el máximo.
function validarMontoCarga(valor) {
  const monto = Number(valor)
  if (!Number.isInteger(monto)) throw new ErrorDeCreditos('El monto tiene que ser un número entero')
  if (monto < CARGA_MINIMA) throw new ErrorDeCreditos(`La carga mínima es de $${CARGA_MINIMA}`)
  if (monto > CARGA_MAXIMA) throw new ErrorDeCreditos(`La carga máxima es de $${CARGA_MAXIMA}`)
  return monto
}

// Ajuste manual de la vendedora: puede sumar (efectivo en caja) o restar
// (corregir un error), pero el saldo nunca queda negativo.
function aplicarAjuste(saldoActual, valor) {
  const monto = Number(valor)
  if (!Number.isInteger(monto) || monto === 0) throw new ErrorDeCreditos('Poné un monto entero distinto de 0')
  if (Math.abs(monto) > CARGA_MAXIMA) throw new ErrorDeCreditos(`El máximo por vez es $${CARGA_MAXIMA}`)
  const nuevo = (Number(saldoActual) || 0) + monto
  if (nuevo < 0) throw new ErrorDeCreditos('El saldo no puede quedar negativo')
  return nuevo
}

// Pagar un pedido: descuenta el total si alcanza.
function aplicarCompra(saldoActual, total) {
  const saldo = Number(saldoActual) || 0
  if (!(total > 0)) throw new ErrorDeCreditos('El total del pedido es inválido')
  if (saldo < total) throw new ErrorDeCreditos(`No te alcanzan los créditos: tenés $${saldo} y el pedido es de $${total}`)
  return saldo - total
}

module.exports = { CARGA_MINIMA, CARGA_MAXIMA, ErrorDeCreditos, validarMontoCarga, aplicarAjuste, aplicarCompra }
