<script setup>
import { computed } from 'vue'
import { ClipboardList, User, ShoppingCart, Coins, Home, UtensilsCrossed, Croissant, CupSoda, LogOut } from 'lucide-vue-next'

const props = defineProps({
  cantidadCarrito: Number,
  seccionActiva: String,
  usuario: Object,
  esVendedoraOMaster: Boolean,
  etiquetaRol: String
})

const emit = defineEmits(['cambiar-seccion', 'abrir-carrito', 'abrir-auth', 'abrir-creditos', 'logout'])

// En el celular el botón de cuenta cierra la sesión: pedimos confirmación
// para que no se cierre con un toque sin querer.
function tocarCuenta() {
  if (!props.usuario) return emit('abrir-auth')
  if (confirm(`Sesión iniciada como ${props.usuario.nombre}. ¿Querés cerrar sesión?`)) emit('logout')
}

// Las mismas secciones se muestran arriba (compu) y en la barra de abajo (celular).
const secciones = computed(() => [
  { id: 'inicio', nombre: 'Inicio', icono: Home },
  { id: 'menu', nombre: 'Menú', icono: UtensilsCrossed },
  { id: 'desayuno', nombre: 'Desayuno', icono: Croissant },
  { id: 'bebidas', nombre: 'Bebidas', icono: CupSoda },
  ...(props.esVendedoraOMaster ? [{ id: 'ventas', nombre: 'Ventas', icono: ClipboardList }] : []),
])

const saldo = computed(() => `$${Number(props.usuario?.creditos || 0).toLocaleString('es-AR')}`)
</script>

<template>
  <!-- ================= BARRA DE ARRIBA ================= -->
  <nav class="sticky top-0 z-30 bg-white/90 backdrop-blur-md border-b border-slate-200 pt-seguro">
    <div class="max-w-6xl mx-auto px-4 sm:px-6 h-16 sm:h-[4.5rem] flex items-center justify-between gap-3">

      <!-- Logo -->
      <button
        @click="$emit('cambiar-seccion', 'inicio')"
        class="flex items-center cursor-pointer select-none shrink-0"
        aria-label="Ir al inicio"
      >
        <img src="/logo-micantina.png" alt="Mi Cantina" class="h-10 sm:h-12 w-auto object-contain" />
      </button>

      <!-- Secciones (solo en pantallas grandes; en celular van abajo) -->
      <div class="hidden md:flex items-center gap-1.5">
        <button
          v-for="s in secciones"
          :key="s.id"
          @click="$emit('cambiar-seccion', s.id)"
          class="px-4 py-2 rounded-full text-sm font-bold transition-all cursor-pointer whitespace-nowrap flex items-center gap-1.5"
          :class="seccionActiva === s.id
            ? (s.id === 'ventas' ? 'bg-slate-900 text-white shadow-sm' : 'bg-sb-red text-white shadow-sm')
            : (s.id === 'ventas' ? 'bg-amber-50 text-amber-800 border border-amber-200 hover:bg-amber-100' : 'text-slate-600 hover:text-slate-900 hover:bg-slate-100')"
        >
          <component :is="s.icono" v-if="s.id === 'ventas'" :size="14" />
          {{ s.id === 'ventas' ? 'Panel de Ventas' : s.nombre }}
        </button>
      </div>

      <!-- Créditos, cuenta y carrito -->
      <div class="flex items-center gap-2 sm:gap-3 shrink-0">
        <button
          v-if="usuario && !esVendedoraOMaster"
          @click="$emit('abrir-creditos')"
          class="h-10 bg-emerald-50 hover:bg-emerald-100 border border-emerald-200 text-emerald-800 px-3 rounded-full font-black text-sm transition-colors cursor-pointer flex items-center gap-1.5 whitespace-nowrap"
          title="Mis créditos"
        >
          <Coins :size="16" /> {{ saldo }}
        </button>

        <!-- Cuenta en compu -->
        <div v-if="usuario" class="hidden md:flex items-center gap-2">
          <span class="text-sm font-bold text-slate-800 flex items-center gap-1">
            <User :size="14" /> {{ usuario.nombre?.split(' ')[0] }}
            <span v-if="esVendedoraOMaster" class="text-[10px] font-black text-amber-600 bg-amber-50 border border-amber-200 px-1.5 py-0.5 rounded-full ml-1">
              {{ etiquetaRol }}
            </span>
          </span>
          <button
            @click="$emit('logout')"
            class="text-xs bg-slate-100 hover:bg-slate-200 text-slate-600 font-bold px-2.5 py-1 rounded-full transition-colors cursor-pointer"
          >
            Salir
          </button>
        </div>
        <button
          v-else
          @click="$emit('abrir-auth')"
          class="hidden md:inline text-sm font-semibold text-slate-700 hover:text-sb-red transition-colors cursor-pointer"
        >
          Ingresar / Registrarse
        </button>

        <!-- Cuenta en celular: un círculo que abre login o salir -->
        <button
          @click="tocarCuenta"
          class="md:hidden w-10 h-10 rounded-full flex items-center justify-center cursor-pointer border"
          :class="usuario ? 'bg-slate-100 border-slate-200 text-slate-700' : 'bg-white border-slate-300 text-slate-700'"
          :aria-label="usuario ? 'Cerrar sesión' : 'Ingresar'"
          :title="usuario ? `${usuario.nombre} · tocá para salir` : 'Ingresar'"
        >
          <LogOut v-if="usuario" :size="17" />
          <User v-else :size="18" />
        </button>

        <button
          @click="$emit('abrir-carrito')"
          class="relative h-10 sm:h-11 bg-sb-yellow hover:bg-sb-yellow-hover active:scale-95 text-slate-900 px-3.5 sm:px-4 rounded-full font-black text-sm transition-all cursor-pointer shadow-sm flex items-center gap-2 whitespace-nowrap"
          aria-label="Mi pedido"
        >
          <ShoppingCart :size="18" /> <span class="hidden sm:inline">Mi Pedido</span>
          <span
            v-if="cantidadCarrito > 0"
            class="absolute -top-1.5 -right-1.5 bg-sb-red text-white text-[11px] font-black min-w-5 h-5 px-1 rounded-full flex items-center justify-center border-2 border-white"
          >
            {{ cantidadCarrito }}
          </span>
        </button>
      </div>
    </div>
  </nav>

  <!-- ================= BARRA DE PESTAÑAS (celular) ================= -->
  <nav class="md:hidden fixed bottom-0 inset-x-0 z-30 bg-white/95 backdrop-blur-md border-t border-slate-200 pb-seguro">
    <div class="flex items-stretch justify-around h-16">
      <button
        v-for="s in secciones"
        :key="s.id"
        @click="$emit('cambiar-seccion', s.id)"
        class="flex-1 flex flex-col items-center justify-center gap-0.5 cursor-pointer active:bg-slate-50"
        :class="seccionActiva === s.id ? 'text-sb-red' : 'text-slate-500'"
        :aria-current="seccionActiva === s.id ? 'page' : undefined"
      >
        <span
          class="w-12 h-7 rounded-full flex items-center justify-center transition-colors"
          :class="seccionActiva === s.id ? 'bg-red-50' : ''"
        >
          <component :is="s.icono" :size="21" :stroke-width="seccionActiva === s.id ? 2.4 : 2" />
        </span>
        <span class="text-[11px] font-bold leading-none">{{ s.nombre }}</span>
      </button>
    </div>
  </nav>
</template>
