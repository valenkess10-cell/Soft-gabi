// Cloud Functions de MiCantina: cobro real con Mercado Pago (Checkout Pro).
//
// Por qué hace falta un servidor: para crear un link de pago hay que usar el
// "Access Token" de la cuenta de Mercado Pago, que es secreto (con él se puede
// operar la cuenta). Si estuviera en la web o en la app, cualquiera podría
// sacarlo. Acá queda guardado como secreto de Firebase y nunca sale del servidor.
//
// Flujo:
//  1. La web/app crea el pedido en Firestore con estadoPago: 'pendiente'.
//  2. Llama a crearPagoMercadoPago({ pedidoId }): acá se recalcula el total
//     con los precios de Firestore y se crea el link de pago.
//  3. El cliente paga en Mercado Pago.
//  4. Mercado Pago avisa a webhookMercadoPago. Acá se consulta el pago a la
//     API de MP (no se confía en lo que dice la notificación) y, si está
//     aprobado y el monto coincide, el pedido pasa a estadoPago: 'aprobado'.
//     La vendedora lo ve al instante en su Panel de Ventas.
//
// Configuración (una sola vez, ver functions/README.md):
//   firebase functions:secrets:set MP_ACCESS_TOKEN

const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https')
const { defineSecret, defineString } = require('firebase-functions/params')
const logger = require('firebase-functions/logger')
const { initializeApp } = require('firebase-admin/app')
const { getFirestore, FieldValue } = require('firebase-admin/firestore')

const { calcularTotal, ErrorDePedido } = require('./lib/total')
const { ErrorDeCreditos, validarMontoCarga, aplicarAjuste, aplicarCompra } = require('./lib/creditos')
const { crearPreferencia, obtenerPago, idDePagoDeNotificacion, estadoSegunPago } = require('./lib/mercadopago')

initializeApp()
const db = getFirestore()

const MP_ACCESS_TOKEN = defineSecret('MP_ACCESS_TOKEN')
// Dirección de la página web, para volver después de pagar.
const URL_WEB = defineString('URL_WEB', { default: 'https://micantina-ef6be.web.app' })

const REGION = 'us-central1'

async function _leerDoc(coleccion, id) {
  if (!id || typeof id !== 'string') return null
  const snap = await db.collection(coleccion).doc(id).get()
  return snap.exists ? snap.data() : null
}

exports.crearPagoMercadoPago = onCall(
  { region: REGION, secrets: [MP_ACCESS_TOKEN], invoker: 'public' },
  async (request) => {
    const uid = request.auth?.uid
    if (!uid) throw new HttpsError('unauthenticated', 'Tenés que tener una sesión abierta')

    const pedidoId = request.data?.pedidoId
    if (typeof pedidoId !== 'string' || !pedidoId) throw new HttpsError('invalid-argument', 'Falta el pedido')

    const ref = db.collection('pedidos').doc(pedidoId)
    const snap = await ref.get()
    if (!snap.exists) throw new HttpsError('not-found', 'No existe ese pedido')
    const pedido = snap.data()

    if (pedido.uid !== uid) throw new HttpsError('permission-denied', 'Ese pedido no es tuyo')
    if (pedido.metodoPago !== 'mercadopago') throw new HttpsError('failed-precondition', 'El pedido no es con Mercado Pago')
    if (pedido.estadoPago === 'aprobado') throw new HttpsError('already-exists', 'Este pedido ya está pagado')

    let calculo
    try {
      calculo = await calcularTotal(
        pedido.items,
        (id) => _leerDoc('productos', id),
        (id) => _leerDoc('combos', id),
      )
    } catch (err) {
      if (err instanceof ErrorDePedido) throw new HttpsError('failed-precondition', err.message)
      throw err
    }
    if (calculo.total <= 0) throw new HttpsError('failed-precondition', 'El total del pedido es inválido')

    const urlNotificacion = `https://${REGION}-${process.env.GCLOUD_PROJECT}.cloudfunctions.net/webhookMercadoPago`
    const urlRetorno = `${URL_WEB.value()}/?pedido=${encodeURIComponent(pedidoId)}`

    let preferencia
    try {
      preferencia = await crearPreferencia({
        accessToken: MP_ACCESS_TOKEN.value(),
        pedidoId,
        numero: pedido.numero,
        total: calculo.total,
        lineas: calculo.lineas,
        urlRetorno,
        urlNotificacion,
      })
    } catch (err) {
      logger.error('No se pudo crear la preferencia de MP', { pedidoId, error: err.message })
      throw new HttpsError('unavailable', 'Mercado Pago no respondió. Probá de nuevo en un rato.')
    }

    // El total "oficial" es el que calculó el servidor.
    await ref.update({
      total: calculo.total,
      estadoPago: 'pendiente',
      mpPreferenciaId: preferencia.id,
    })

    return { initPoint: preferencia.initPoint, total: calculo.total }
  },
)

exports.webhookMercadoPago = onRequest(
  { region: REGION, secrets: [MP_ACCESS_TOKEN], invoker: 'public' },
  async (req, res) => {
    try {
      const pagoId = idDePagoDeNotificacion(req.query, req.body)
      if (!pagoId) {
        res.status(200).send('ignorado')
        return
      }

      // Nunca confiamos en la notificación: le preguntamos el pago a MP.
      const pago = await obtenerPago({ accessToken: MP_ACCESS_TOKEN.value(), pagoId })
      const pedidoId = pago.external_reference
      if (!pedidoId) {
        res.status(200).send('sin pedido')
        return
      }

      // Pago de una carga de créditos (la referencia es "carga:<id>").
      if (String(pedidoId).startsWith('carga:')) {
        await _acreditarCarga(String(pedidoId).slice('carga:'.length), pago)
        res.status(200).send('ok')
        return
      }

      const ref = db.collection('pedidos').doc(String(pedidoId))
      await db.runTransaction(async (tx) => {
        const snap = await tx.get(ref)
        if (!snap.exists) return
        const nuevoEstado = estadoSegunPago(pago, snap.data())
        if (!nuevoEstado) return
        tx.update(ref, {
          estadoPago: nuevoEstado,
          mpPagoId: String(pago.id),
          mpEstado: pago.status,
          pagadoEn: nuevoEstado === 'aprobado' ? FieldValue.serverTimestamp() : null,
        })
      })
      res.status(200).send('ok')
    } catch (err) {
      logger.error('Error procesando notificación de MP', { error: err.message })
      // 500 => Mercado Pago reintenta la notificación más tarde.
      res.status(500).send('error')
    }
  },
)

// =====================================================================
// CRÉDITOS: la "plata de la app" de cada alumno (usuarios/{uid}.creditos).
//
// El saldo solo lo cambia este servidor (las reglas de Firestore no dejan
// que la web o la app lo toquen). Cada movimiento queda registrado en la
// colección creditosMovimientos para que el alumno y la vendedora vean el
// historial. Formas de cargar:
//  - Los papás pagan un link de Mercado Pago (crearCargaCreditos). Pueden
//    pagar con su cuenta o con tarjeta, aunque el alumno no tenga MP.
//  - La vendedora suma créditos a mano cuando le pagan en efectivo
//    (ajustarCreditos).
// =====================================================================

function _movimiento(tx, { uid, tipo, monto, saldo, detalle, por = null, pedidoId = null }) {
  tx.set(db.collection('creditosMovimientos').doc(), {
    uid, tipo, monto, saldo, detalle, por, pedidoId,
    fecha: FieldValue.serverTimestamp(),
  })
}

async function _exigirStaff(uid) {
  const snap = await db.collection('usuarios').doc(uid).get()
  const rol = snap.exists ? snap.data().rol : null
  if (rol !== 'vendedora' && rol !== 'master') {
    throw new HttpsError('permission-denied', 'Solo la vendedora puede cargar créditos a mano')
  }
  return snap.data()
}

function _convertirError(err) {
  if (err instanceof HttpsError) return err
  if (err instanceof ErrorDeCreditos || err instanceof ErrorDePedido) {
    return new HttpsError('failed-precondition', err.message)
  }
  logger.error('Error inesperado con créditos', { error: err.message })
  return new HttpsError('internal', 'Algo salió mal. Probá de nuevo.')
}

// Paga un pedido ya creado (metodoPago 'creditos', estadoPago 'pendiente')
// descontando el saldo del alumno. El total se recalcula acá con los precios
// de Firestore. Si no alcanza, el pedido queda 'rechazado' y no se cobra nada.
exports.pagarConCreditos = onCall({ region: REGION, invoker: 'public' }, async (request) => {
  const uid = request.auth?.uid
  if (!uid) throw new HttpsError('unauthenticated', 'Tenés que iniciar sesión')
  const pedidoId = request.data?.pedidoId
  if (typeof pedidoId !== 'string' || !pedidoId) throw new HttpsError('invalid-argument', 'Falta el pedido')

  const refPedido = db.collection('pedidos').doc(pedidoId)
  const refUsuario = db.collection('usuarios').doc(uid)
  try {
    const pedido0 = (await refPedido.get()).data()
    if (!pedido0) throw new HttpsError('not-found', 'No existe ese pedido')
    if (pedido0.uid !== uid) throw new HttpsError('permission-denied', 'Ese pedido no es tuyo')
    if (pedido0.metodoPago !== 'creditos') throw new HttpsError('failed-precondition', 'El pedido no es con créditos')

    const { total } = await calcularTotal(
      pedido0.items,
      (id) => _leerDoc('productos', id),
      (id) => _leerDoc('combos', id),
    )

    return await db.runTransaction(async (tx) => {
      const [snapPedido, snapUsuario] = await Promise.all([tx.get(refPedido), tx.get(refUsuario)])
      const pedido = snapPedido.data()
      if (pedido.estadoPago === 'aprobado') return { saldo: snapUsuario.data()?.creditos ?? 0, total: pedido.total }
      if (pedido.estadoPago !== 'pendiente') throw new HttpsError('failed-precondition', 'Este pedido ya no se puede pagar')

      const saldoActual = snapUsuario.data()?.creditos ?? 0
      let nuevo
      try {
        nuevo = aplicarCompra(saldoActual, total)
      } catch (err) {
        // No alcanza: el pedido no se cobra y la vendedora lo ve rechazado.
        tx.update(refPedido, { estadoPago: 'rechazado', total })
        return { error: err.message, saldo: saldoActual, total }
      }
      tx.update(refUsuario, { creditos: nuevo })
      tx.update(refPedido, { estadoPago: 'aprobado', total, pagadoEn: FieldValue.serverTimestamp() })
      _movimiento(tx, {
        uid, tipo: 'compra', monto: -total, saldo: nuevo, pedidoId,
        detalle: `Pedido #${String(pedido.numero).padStart(3, '0')}`,
      })
      return { saldo: nuevo, total }
    }).then((r) => {
      if (r.error) throw new HttpsError('failed-precondition', r.error)
      return r
    })
  } catch (err) {
    throw _convertirError(err)
  }
})

// Crea un link de Mercado Pago para que los papás carguen créditos en la
// cuenta del alumno. El alumno se lo manda por WhatsApp y ellos lo pagan.
exports.crearCargaCreditos = onCall(
  { region: REGION, secrets: [MP_ACCESS_TOKEN], invoker: 'public' },
  async (request) => {
    const uid = request.auth?.uid
    if (!uid || request.auth.token?.firebase?.sign_in_provider === 'anonymous') {
      throw new HttpsError('unauthenticated', 'Para tener créditos tenés que crear una cuenta')
    }
    let monto
    try {
      monto = validarMontoCarga(request.data?.monto)
    } catch (err) {
      throw _convertirError(err)
    }
    const usuario = (await db.collection('usuarios').doc(uid).get()).data()
    if (!usuario) throw new HttpsError('failed-precondition', 'No encontramos tu cuenta')

    const refCarga = db.collection('cargasCreditos').doc()
    const urlNotificacion = `https://${REGION}-${process.env.GCLOUD_PROJECT}.cloudfunctions.net/webhookMercadoPago`
    let preferencia
    try {
      preferencia = await crearPreferencia({
        accessToken: MP_ACCESS_TOKEN.value(),
        pedidoId: refCarga.id,
        numero: 0,
        total: monto,
        lineas: [{ titulo: `Créditos para ${usuario.nombre}`, cantidad: 1 }],
        urlRetorno: `${URL_WEB.value()}/?carga=${encodeURIComponent(refCarga.id)}`,
        urlNotificacion,
        titulo: `Créditos MiCantina para ${usuario.nombre}`.slice(0, 120),
        referencia: `carga:${refCarga.id}`,
        venceEnHoras: 72,
      })
    } catch (err) {
      logger.error('No se pudo crear la carga de créditos', { error: err.message })
      throw new HttpsError('unavailable', 'Mercado Pago no respondió. Probá de nuevo en un rato.')
    }
    await refCarga.set({
      uid,
      nombre: usuario.nombre ?? '',
      monto,
      estado: 'pendiente',
      initPoint: preferencia.initPoint,
      mpPreferenciaId: preferencia.id,
      fecha: FieldValue.serverTimestamp(),
    })
    return { cargaId: refCarga.id, initPoint: preferencia.initPoint, monto }
  },
)

// La llama el webhook cuando Mercado Pago avisa del pago de una carga.
async function _acreditarCarga(cargaId, pago) {
  const refCarga = db.collection('cargasCreditos').doc(cargaId)
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(refCarga)
    if (!snap.exists) return
    const carga = snap.data()
    const estado = estadoSegunPago(pago, { total: carga.monto, estadoPago: carga.estado })
    if (!estado) return
    if (estado === 'rechazado') {
      tx.update(refCarga, { estado, mpPagoId: String(pago.id), mpEstado: pago.status })
      return
    }
    const refUsuario = db.collection('usuarios').doc(carga.uid)
    const snapUsuario = await tx.get(refUsuario)
    const nuevo = (snapUsuario.data()?.creditos ?? 0) + carga.monto
    tx.update(refUsuario, { creditos: nuevo })
    tx.update(refCarga, {
      estado: 'aprobado', mpPagoId: String(pago.id), mpEstado: pago.status,
      acreditadaEn: FieldValue.serverTimestamp(),
    })
    _movimiento(tx, {
      uid: carga.uid, tipo: 'carga', monto: carga.monto, saldo: nuevo,
      detalle: 'Carga con Mercado Pago',
    })
  })
}

// La vendedora suma (o corrige) créditos a mano, por ejemplo cuando un papá
// le paga en efectivo en la cantina.
exports.ajustarCreditos = onCall({ region: REGION, invoker: 'public' }, async (request) => {
  const uid = request.auth?.uid
  if (!uid) throw new HttpsError('unauthenticated', 'Tenés que iniciar sesión')
  const staff = await _exigirStaff(uid)
  const alumnoUid = request.data?.uid
  if (typeof alumnoUid !== 'string' || !alumnoUid) throw new HttpsError('invalid-argument', 'Falta el alumno')
  const nota = String(request.data?.nota ?? '').trim().slice(0, 120)

  const refAlumno = db.collection('usuarios').doc(alumnoUid)
  try {
    return await db.runTransaction(async (tx) => {
      const snap = await tx.get(refAlumno)
      if (!snap.exists) throw new HttpsError('not-found', 'No existe ese alumno')
      const nuevo = aplicarAjuste(snap.data().creditos ?? 0, request.data?.monto)
      const monto = Number(request.data.monto)
      tx.update(refAlumno, { creditos: nuevo })
      _movimiento(tx, {
        uid: alumnoUid,
        tipo: monto > 0 ? 'carga' : 'ajuste',
        monto,
        saldo: nuevo,
        detalle: nota || (monto > 0 ? 'Carga en la cantina' : 'Corrección de saldo'),
        por: staff.nombre ?? '',
      })
      return { saldo: nuevo }
    })
  } catch (err) {
    throw _convertirError(err)
  }
})
