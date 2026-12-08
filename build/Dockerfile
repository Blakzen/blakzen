# Entorno de construcción: archiso solo funciona sobre Arch, así que se ejecuta en un contenedor.
FROM archlinux:latest
RUN pacman -Syu --noconfirm --needed archiso grub && pacman -Scc --noconfirm
