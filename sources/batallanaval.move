module batallanaval::batallanaval {
    // use sui::object::{Self, UID};
    // use sui::tx_context::{Self, TxContext};
    // use sui::transfer;
    // use std::vector;

    // Constantes
    const TABLERO_TOTAL_SIZE: u64 = 100; // 10x10
    
    // Códigos de error
    const E_PARTIDA_NO_EXISTE: u64 = 1;
    const E_NO_ES_TU_TURNO: u64 = 2;
    const E_POSICION_INVALIDA: u64 = 3;
    const E_YA_ATACADA: u64 = 4;
    const E_JUGADOR_NO_VALIDO: u64 = 5;
    const E_PARTIDA_TERMINADA: u64 = 6;
    const E_TAMAGNO_INVALIDO: u64 = 7;
    const E_POSICION_OCUPADA: u64 = 8;
    const E_PARTIDA_LLENA: u64 = 9;

    // Estados del juego
    const ESTADO_ESPERANDO: u8 = 0;
    const ESTADO_JUGANDO: u8 = 1;
    const ESTADO_TERMINADO: u8 = 2;

    // Valores del tablero
    const AGUA: u8 = 0;
    const IMPACTO_OFFSET: u8 = 10;

    /// Estructura principal del juego que contiene toda la información de la partida
    /// Ahora tiene la habilidad `key` y `store` para ser compartida
    public struct Partida has key, store {
        id: UID,
        jugador1: address,
        jugador2: address,
        turno: address,
        estado: u8,
        tablero1: vector<u8>,
        tablero2: vector<u8>,
        ataques1: vector<u8>,
        ataques2: vector<u8>,
        ganador: address,
    }

    /// Crea una nueva partida de batalla naval
    /// Ahora se crea como objeto compartido para que cualquiera pueda unirse
    public fun crear_partida(ctx: &mut TxContext) {
        let sender = tx_context::sender(ctx);
        let mut partida = Partida {
            id: object::new(ctx),
            jugador1: sender,
            jugador2: @0x0, // Dirección vacía hasta que se una el segundo jugador
            turno: sender,
            estado: ESTADO_ESPERANDO,
            tablero1: vector::empty<u8>(),
            tablero2: vector::empty<u8>(),
            ataques1: vector::empty<u8>(),
            ataques2: vector::empty<u8>(),
            ganador: @0x0,
        };

        // Inicializar tableros vacíos (todo agua)
        let mut i = 0;
        while (i < TABLERO_TOTAL_SIZE) {
            vector::push_back(&mut partida.tablero1, AGUA);
            vector::push_back(&mut partida.tablero2, AGUA);
            vector::push_back(&mut partida.ataques1, AGUA);
            vector::push_back(&mut partida.ataques2, AGUA);
            i = i + 1;
        };

        // ¡CAMBIO CLAVE! Usar transfer::share_object en lugar de transfer::transfer
        transfer::share_object(partida);
    }

    /// Permite que un segundo jugador se una a la partida
    /// Ahora cualquier address puede llamar esta función porque el objeto es compartido
    public fun unirse_partida(partida: &mut Partida, ctx: &mut TxContext) {
        let sender = tx_context::sender(ctx);
        
        // Verificar que la partida esté esperando jugadores
        assert!(partida.estado == ESTADO_ESPERANDO, E_PARTIDA_NO_EXISTE);
        
        // Verificar que no sea el mismo jugador que creó la partida
        assert!(sender != partida.jugador1, E_JUGADOR_NO_VALIDO);
        
        // Verificar que no haya ya un segundo jugador
        assert!(partida.jugador2 == @0x0, E_PARTIDA_LLENA);
        
        partida.jugador2 = sender;
        partida.estado = ESTADO_JUGANDO;
    }

    /// Coloca un barco en el tablero del jugador
    public fun colocar_barco(
        partida: &mut Partida, 
        posicion: u64, 
        tamagno: u8, 
        horizontal: bool, 
        ctx: &mut TxContext
    ) {
        let sender = tx_context::sender(ctx);
        assert!(partida.estado != ESTADO_TERMINADO, E_PARTIDA_TERMINADA);
        assert!(posicion < TABLERO_TOTAL_SIZE, E_POSICION_INVALIDA);
        assert!(tamagno >= 1 && tamagno <= 5, E_TAMAGNO_INVALIDO);

        let tablero = if (sender == partida.jugador1) {
            &mut partida.tablero1
        } else if (sender == partida.jugador2) {
            &mut partida.tablero2
        } else {
            abort E_JUGADOR_NO_VALIDO
        };

        // Validar que el barco cabe en el tablero
        if (horizontal) {
            let col_inicio = posicion % 10;
            assert!(col_inicio + (tamagno as u64) <= 10, E_POSICION_INVALIDA);
        } else {
            let fila_inicio = posicion / 10;
            assert!(fila_inicio + (tamagno as u64) <= 10, E_POSICION_INVALIDA);
        };

        // Colocar barco
        let mut i = 0;
        while (i < tamagno) {
            let pos_actual = if (horizontal) {
                posicion + (i as u64)
            } else {
                posicion + (i as u64) * 10
            };
            assert!(*vector::borrow(tablero, pos_actual) == AGUA, E_POSICION_OCUPADA);
            *vector::borrow_mut(tablero, pos_actual) = tamagno;
            i = i + 1;
        };
    }

    /// Realiza un ataque a una posición específica del tablero enemigo
    public fun atacar(partida: &mut Partida, posicion: u64, ctx: &mut TxContext) {
        let sender = tx_context::sender(ctx);
        assert!(partida.estado == ESTADO_JUGANDO, E_PARTIDA_TERMINADA);
        assert!(sender == partida.turno, E_NO_ES_TU_TURNO);
        assert!(posicion < TABLERO_TOTAL_SIZE, E_POSICION_INVALIDA);

        let (tablero_enemigo, mis_ataques) = if (sender == partida.jugador1) {
            (&mut partida.tablero2, &mut partida.ataques1)
        } else {
            (&mut partida.tablero1, &mut partida.ataques2)
        };

        // Verificar que no hayamos atacado esta posición antes
        let ataque_previo = *vector::borrow(mis_ataques, posicion);
        assert!(ataque_previo == AGUA, E_YA_ATACADA);

        // Obtener valor de la posición atacada
        let valor_objetivo = vector::borrow_mut(tablero_enemigo, posicion);
        let resultado = *valor_objetivo;

        if (resultado == AGUA) {
            // Miss - marcar como agua atacada
            *vector::borrow_mut(mis_ataques, posicion) = 1;
        } else {
            // Hit - marcar el barco como impactado
            *valor_objetivo = resultado + IMPACTO_OFFSET;
            *vector::borrow_mut(mis_ataques, posicion) = resultado + IMPACTO_OFFSET;
        };

        // Cambiar turno
        partida.turno = if (partida.turno == partida.jugador1) {
            partida.jugador2
        } else {
            partida.jugador1
        };

        // Verificar si hay ganador
        verificar_ganador(partida);
    }

    /// Verifica si algún jugador ha ganado
    fun verificar_ganador(partida: &mut Partida) {
        let barcos_j1 = contar_barcos_activos(&partida.tablero1);
        let barcos_j2 = contar_barcos_activos(&partida.tablero2);

        if (barcos_j1 == 0) {
            partida.ganador = partida.jugador2;
            partida.estado = ESTADO_TERMINADO;
        } else if (barcos_j2 == 0) {
            partida.ganador = partida.jugador1;
            partida.estado = ESTADO_TERMINADO;
        };
    }

    /// Cuenta cuántos segmentos de barco no impactados quedan
    fun contar_barcos_activos(tablero: &vector<u8>): u64 {
        let mut i = 0;
        let mut contador = 0;
        let tamagno = vector::length(tablero);
        
        while (i < tamagno) {
            let valor = *vector::borrow(tablero, i);
            if (valor >= 1 && valor <= 5) {
                contador = contador + 1;
            };
            i = i + 1;
        };
        contador
    }

    /// Reinicia el tablero de un jugador
    public fun reiniciar_tablero(partida: &mut Partida, ctx: &mut TxContext) {
        let sender = tx_context::sender(ctx);
        assert!(partida.estado == ESTADO_JUGANDO, E_PARTIDA_TERMINADA);

        let tablero = if (sender == partida.jugador1) {
            &mut partida.tablero1
        } else if (sender == partida.jugador2) {
            &mut partida.tablero2
        } else {
            abort E_JUGADOR_NO_VALIDO
        };

        let mut i = 0;
        while (i < TABLERO_TOTAL_SIZE) {
            *vector::borrow_mut(tablero, i) = AGUA;
            i = i + 1;
        };
    }

    // === FUNCIONES DE CONSULTA ===

    /// Obtiene el estado actual de la partida
    public fun obtener_estado(partida: &Partida): u8 {
        partida.estado
    }

    /// Obtiene de quién es el turno actual
    public fun obtener_turno(partida: &Partida): address {
        partida.turno
    }

    /// Obtiene el ganador de la partida
    public fun obtener_ganador(partida: &Partida): address {
        partida.ganador
    }

    /// Obtiene los jugadores de la partida
    public fun obtener_jugadores(partida: &Partida): (address, address) {
        (partida.jugador1, partida.jugador2)
    }

    /// Obtiene una posición específica del tablero propio
    public fun obtener_posicion_tablero(partida: &Partida, posicion: u64, ctx: &TxContext): u8 {
        let sender = tx_context::sender(ctx);
        assert!(posicion < TABLERO_TOTAL_SIZE, E_POSICION_INVALIDA);

        if (sender == partida.jugador1) {
            *vector::borrow(&partida.tablero1, posicion)
        } else if (sender == partida.jugador2) {
            *vector::borrow(&partida.tablero2, posicion)
        } else {
            abort E_JUGADOR_NO_VALIDO
        }
    }

    /// Obtiene una posición específica de los ataques realizados
    public fun obtener_posicion_ataques(partida: &Partida, posicion: u64, ctx: &TxContext): u8 {
        let sender = tx_context::sender(ctx);
        assert!(posicion < TABLERO_TOTAL_SIZE, E_POSICION_INVALIDA);

        if (sender == partida.jugador1) {
            *vector::borrow(&partida.ataques1, posicion)
        } else if (sender == partida.jugador2) {
            *vector::borrow(&partida.ataques2, posicion)
        } else {
            abort E_JUGADOR_NO_VALIDO
        }
    }

    /// Verifica si un jugador es parte de la partida
    public fun es_jugador_valido(partida: &Partida, jugador: address): bool {
        jugador == partida.jugador1 || jugador == partida.jugador2
    }
}