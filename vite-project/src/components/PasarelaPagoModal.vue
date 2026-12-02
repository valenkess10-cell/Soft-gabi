<script setup>
import { ref, computed, watch } from 'vue'
import { CreditCard, X, Smartphone, Wallet, Banknote, Store, Loader2, Clock, ShieldCheck, Coins } from 'lucide-vue-next'
import { metodosPago, horariosDeRetiro } from '../data/pedidos.js'
import { useCantina } from '../composables/useCantina.js'

const props = defineProps({
  mostrar: Boolean,
  total: Number,
  // Los maneja App.vue mientras guarda el pedido / pide el link de pago.
  procesando: Boolean,
  error: { type: String, default: '' },
})

const emit = defineEmits(['cerrar', 'pago-exitoso', 'abrir-creditos', 'abrir-auth'])

const { usuario } = useCantina()
const saldo = computed(() => Number(usuario.value?.creditos) || 0)
const alcanzanCreditos = computed(() => !!usuario.value && saldo.value >= props.total)

const iconos = { transferencia: Smartphone, mercadopago: Wallet, tarjeta: CreditCard, efectivo: Banknote, creditos: Coins }
const metodos = metodosPago.map((m) => ({ ...m, icono: iconos[m.id] }))

const tipoPago = ref('transferencia')
const copiado = ref(false)
const pagaCon = ref('')
const errorEfectivo = ref('')
const horaRetiro = ref('') // '' = lo antes posible
const horarios = ref([])

const alias = 'lata.isae'

watch(tipoPago, () => { errorEfectivo.value = '' })
watch(() => props.mostrar, (abierto) => {
  if (abierto) {
    pagaCon.value = ''
    errorEfectivo.value = ''
    horaRetiro.value = ''
    horarios.value = horariosDeRetiro(new Date())
  }
})

const copiarAlias = () => {
  navigator.clipboard.writeText(alias)
  copiado.value = true
  setTimeout(() => (copiado.value = false), 2000)
}

const vuelto = computed(() => {
  const valor = Number(pagaCon.value)
  if (!pagaCon.value || Number.isNaN(valor)) return null
  return valor - props.total
})

const confirmarPago = () => {
  errorEfectivo.value = ''
  if (tipoPago.value === 'creditos' && !alcanzanCreditos.value) return

  if (tipoPago.value === 'efectivo') {
    const valor = Number(pagaCon.value)
    if (!pagaCon.value || Number.isNaN(valor) || valor < props.total) {
      errorEfectivo.value = `Poné con cuánto efectivo pagás (mínimo $${props.total.toLocaleString('es-AR')})`
      return
    }
  }

  const detalle = { horaRetiro: horaRetiro.value || null }
  if (tipoPago.value === 'efectivo') {
    const valor = Number(pagaCon.value)
    detalle.pagaCon = valor
    detalle.vuelto = valor - props.total
  }
  emit('pago-exitoso', tipoPago.value, detalle)
}

const textoBoton = computed(() => {
  if (props.procesando) return tipoPago.value === 'mercadopago' ? 'Abriendo Mercado Pago...' : 'Registrando Pedido...'
  if (tipoPago.value === 'creditos') return 'Pagar con créditos'
  return tipoPago.value === 'mercadopago' ? 'Pagar con Mercado Pago' : 'Confirmar Pedido'
})
</script>

<template>
  <div
    v-if="mostrar"
    class="fixed inset-0 z-50 flex items-end sm:items-center justify-center sm:p-4 bg-slate-900/60 backdrop-blur-xs transition-opacity"
  >
    <div class="hoja-movil bg-white rounded-t-3xl sm:rounded-3xl sm:max-w-md w-full max-h-[94dvh] overflow-y-auto p-5 sm:p-6 border border-slate-200 shadow-2xl pb-[calc(1.25rem+env(safe-area-inset-bottom))] sm:pb-6">

      <!-- Header -->
      <div class="flex justify-between items-center pb-4 border-b border-slate-100">
        <div class="flex items-center gap-2">
          <CreditCard :size="20" class="text-slate-700" />
          <h3 class="text-lg font-black text-slate-900">Abonar Pedido</h3>
        </div>
        <button
          @click="$emit('cerrar')"
          class="w-7 h-7 rounded-full bg-slate-100 hover:bg-slate-200 text-slate-600 font-black text-xs flex items-center justify-center transition-colors cursor-pointer"
        >
          <X :size="14" />
        </button>
      </div>

      <!-- Selector de modalidad -->
      <div class="grid grid-cols-2 gap-2 my-4 bg-slate-100 p-1.5 rounded-2xl border border-slate-200">
        <button
          v-for="(m, i) in metodos"
          :key="m.id"
          @click="tipoPago = m.id"
          class="py-2 rounded-xl text-xs font-black transition-all cursor-pointer flex items-center justify-center gap-1.5"
          :class="[
            tipoPago === m.id ? 'bg-sb-red text-white shadow-sm' : 'text-slate-600 hover:text-slate-900',
            metodos.length % 2 && i === metodos.length - 1 ? 'col-span-2' : '',
          ]"
        >
          <component :is="m.icono" :size="14" /> {{ m.nombre }}
        </button>
      </div>

      <!-- Total -->
      <div class="bg-slate-50 p-4 rounded-2xl border border-slate-200 text-center mb-4">
        <span class="text-xs font-bold text-slate-500 block">Total a pagar</span>
        <span class="text-3xl font-black text-sb-red">${{ total.toLocaleString('es-AR') }}</span>
      </div>

      <!-- DETALLE: TRANSFERENCIA -->
      <div v-if="tipoPago === 'transferencia'" class="space-y-4">
        <div class="flex flex-col items-center justify-center bg-slate-50 p-4 rounded-2xl border border-slate-200">
          <img
            :src="`https://api.qrserver.com/v1/create-qr-code/?size=180x180&data=Alias:${alias}_Monto:${total}`"
            alt="Código QR de Pago"
            class="w-40 h-40 rounded-xl border border-slate-200 shadow-sm"
          />
          <p class="text-[11px] font-bold text-slate-500 mt-2">Escaneá desde tu banco o app de pagos</p>
        </div>

        <div class="bg-slate-100 p-3.5 rounded-2xl border border-slate-200 flex items-center justify-between">
          <div>
            <span class="text-[10px] font-bold text-slate-400 uppercase tracking-wider block">Alias / CBU</span>
            <span class="text-base font-black text-slate-900">{{ alias }}</span>
          </div>
          <button
            @click="copiarAlias"
            class="bg-slate-900 hover:bg-slate-800 active:scale-95 text-white text-xs font-black px-3.5 py-2 rounded-xl transition-all cursor-pointer"
          >
            {{ copiado ? '¡Copiado!' : 'Copiar' }}
          </button>
        </div>
      </div>

      <!-- DETALLE: MERCADO PAGO (cobro real, ver functions/index.js) -->
      <div v-else-if="tipoPago === 'mercadopago'" class="bg-sky-50 border border-sky-200 rounded-2xl p-5 text-center space-y-2">
        <Wallet :size="32" class="text-sky-600 mx-auto" />
        <h4 class="text-sm font-black text-sky-950">Pagás dentro de Mercado Pago</h4>
        <p class="text-xs text-sky-800 font-medium">
          Te llevamos a Mercado Pago para pagar con dinero en cuenta, tarjeta guardada o débito.
          Cuando se acredita, tu pedido queda pagado solo y vuelve a esta página.
        </p>
        <p class="text-[11px] text-sky-700 font-bold flex items-center justify-center gap-1">
          <ShieldCheck :size="12" /> No guardamos datos de tu tarjeta
        </p>
      </div>

      <!-- DETALLE: TARJETA -->
      <div v-else-if="tipoPago === 'tarjeta'" class="bg-indigo-50 border border-indigo-200 rounded-2xl p-5 text-center space-y-2">
        <CreditCard :size="32" class="text-indigo-600 mx-auto" />
        <h4 class="text-sm font-black text-indigo-900">Pago con Tarjeta</h4>
        <p class="text-xs text-indigo-800 font-medium">
          Pagás con débito o crédito en la caja al retirar tu pedido, por
          <strong class="font-black text-indigo-950">${{ total.toLocaleString('es-AR') }}</strong>.
        </p>
      </div>

      <!-- DETALLE: CRÉDITOS (la "plata de la app", ver functions/index.js) -->
      <div v-else-if="tipoPago === 'creditos'" class="bg-emerald-50 border border-emerald-200 rounded-2xl p-5 text-center space-y-2">
        <Coins :size="32" class="text-emerald-600 mx-auto" />
        <template v-if="!usuario">
          <h4 class="text-sm font-black text-emerald-950">Necesitás una cuenta</h4>
          <p class="text-xs text-emerald-800 font-medium">Los créditos se guardan en tu cuenta. Creala gratis y pedile a tus papás que te carguen.</p>
          <button @click="$emit('abrir-auth')" class="text-xs font-black bg-emerald-600 hover:bg-emerald-700 text-white px-4 py-2 rounded-xl cursor-pointer">Crear cuenta / Ingresar</button>
        </template>
        <template v-else>
          <h4 class="text-sm font-black text-emerald-950">Tu saldo: ${{ saldo.toLocaleString('es-AR') }}</h4>
          <p v-if="alcanzanCreditos" class="text-xs text-emerald-800 font-medium">
            Después de este pedido te quedan <strong class="font-black">${{ (saldo - total).toLocaleString('es-AR') }}</strong>.
          </p>
          <template v-else>
            <p class="text-xs font-bold text-sb-red">Te faltan ${{ (total - saldo).toLocaleString('es-AR') }} para este pedido.</p>
            <button @click="$emit('abrir-creditos')" class="text-xs font-black bg-emerald-600 hover:bg-emerald-700 text-white px-4 py-2 rounded-xl cursor-pointer">Cargar créditos</button>
          </template>
        </template>
      </div>

      <!-- DETALLE: EFECTIVO -->
      <div v-else class="bg-amber-50 border border-amber-200 rounded-2xl p-5 text-center space-y-3">
        <Store :size="32" class="text-amber-600 mx-auto" />
        <h4 class="text-sm font-black text-amber-900">Pago en Mostrador</h4>
        <p class="text-xs text-amber-800 font-medium">
          Abonás los <strong class="font-black text-amber-950">${{ total.toLocaleString('es-AR') }}</strong> en efectivo al retirar tu pedido.
        </p>

        <div class="text-left pt-1">
          <label class="block text-xs font-bold text-amber-900 mb-1">¿Con cuánto efectivo pagás?</label>
          <input
            v-model="pagaCon"
            type="number"
            min="0"
            :placeholder="`Ej: ${total.toLocaleString('es-AR')}`"
            class="w-full px-3.5 py-2.5 rounded-xl border border-amber-300 bg-white text-sm font-bold focus:outline-none focus:ring-2 focus:ring-sb-red"
          />
          <p v-if="vuelto !== null && vuelto >= 0" class="text-xs font-bold text-amber-800 mt-1.5">
            Te llevás <strong class="font-black text-amber-950">${{ vuelto.toLocaleString('es-AR') }}</strong> de vuelto
          </p>
          <p v-if="errorEfectivo" class="text-xs font-bold text-sb-red mt-1.5">{{ errorEfectivo }}</p>
        </div>
      </div>

      <!-- Hora de retiro -->
      <div class="mt-4">
        <label class="block text-xs font-black text-slate-700 mb-1.5 flex items-center gap-1.5">
          <Clock :size="14" /> ¿Cuándo lo retirás?
        </label>
        <select
          v-model="horaRetiro"
          class="w-full px-3.5 py-2.5 rounded-xl border border-slate-300 bg-white text-sm font-bold focus:outline-none focus:ring-2 focus:ring-sb-red"
        >
          <option value="">Lo antes posible</option>
          <option v-for="h in horarios" :key="h" :value="h">{{ h }}</option>
        </select>
      </div>

      <p v-if="error" class="text-xs font-bold text-sb-red mt-3 text-center">{{ error }}</p>

      <!-- Botón de Confirmación -->
      <button
        @click="confirmarPago"
        :disabled="procesando || (tipoPago === 'creditos' && !alcanzanCreditos)"
        class="w-full mt-4 bg-sb-red hover:bg-red-700 active:scale-95 text-white font-black py-3.5 rounded-2xl text-xs shadow-md transition-all flex items-center justify-center gap-2 cursor-pointer disabled:opacity-50"
      >
        <Loader2 v-if="procesando" :size="16" class="animate-spin" />
        <span>{{ textoBoton }}</span>
      </button>

    </div>
  </div>
</template>
