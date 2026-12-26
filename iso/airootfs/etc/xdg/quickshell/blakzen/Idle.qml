import Quickshell
import Quickshell.Wayland
import QtQuick

// Inactividad: apaga la pantalla (y bloquea) y suspende según Ajustes → Energía.
// IdleMonitor solo se activa dentro del árbol del shell, por eso no está en el singleton Power.
// En Quickshell 0.3.2 un IdleMonitor no recoge los cambios de timeout: cada Variants tiene como modelo
// el propio valor, así que al cambiarlo (o al cargarse las preferencias) el monitor se crea de nuevo.
// Las apps que piden que no se apague nada (vídeo, videollamadas) se respetan (respectInhibitors).
Scope {
    // Si el escritorio se reinicia o se recarga con la pantalla apagada, estos vigilantes empiezan de cero y no
    // sabrían que hay que encenderla al volver. (Si ya está encendida, Hyprland no hace nada.)
    Component.onCompleted: Power.dpms(true)

    // 20 s antes de apagar la pantalla, se oscurece (Dim.qml): cualquier movimiento lo deshace
    Variants {
        model: Power.screenOff > 0 ? [Power.screenOff] : []
        Scope {
            required property int modelData
            IdleMonitor {
                timeout: Math.max(10, modelData * 60 - 20)
                respectInhibitors: true
                onIsIdleChanged: Ui.dimmed = isIdle
            }
        }
    }
    Variants {
        model: Power.screenOff > 0 ? [Power.screenOff] : []
        Scope {
            required property int modelData
            IdleMonitor {
                timeout: modelData * 60
                respectInhibitors: true
                onIsIdleChanged: {
                    if (isIdle) { if (Power.lockOnIdle) Lock.lock(); Power.dpms(false); }
                    else Power.dpms(true);
                }
            }
        }
    }
    Variants {
        model: Power.suspendAfter > 0 ? [Power.suspendAfter] : []
        Scope {
            required property int modelData
            IdleMonitor {
                timeout: modelData * 60
                respectInhibitors: true
                onIsIdleChanged: if (isIdle) Power.suspend()
            }
        }
    }
}
