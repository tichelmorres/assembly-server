format ELF64 executable

;; ┌───────┐
;; │ CODES │
;; └───────┘

SYSREAD       equ 0
SYSWRITE      equ 1
SYSCLOSE      equ 3
SYSSOCK       equ 41
SYSACCEPT     equ 43
SYSBIND       equ 49
SYSLISTEN     equ 50
SYSSETSOCKOPT equ 54
SYSEXIT       equ 60

EXIT_SUCCESS equ 0
EXIT_FAILURE equ 1

STDIN  equ 0
STDOUT equ 1
STDERR equ 2

AF_INET      equ 2
SOCK_STREAM  equ 1
TCP_IP       equ 0
SOL_SOCKET   equ 1
SO_REUSEADDR equ 2
INADDR_ANY   equ 0
PORT         equ 14619       ;; 6969 in network byte order
MAX_CONN     equ 56
REQ_MAX      equ 2048

;; ┌──────────┐
;; │ syscalls │
;; └──────────┘

macro sys nr, a1, a2, a3, a4, a5 {
        mov rax, nr
        if ~ a1 eq
                mov rdi, a1
        end if
        if ~ a2 eq
                mov rsi, a2
        end if
        if ~ a3 eq
                mov rdx, a3
        end if
        if ~ a4 eq
                mov r10, a4
        end if
        if ~ a5 eq
                mov r8, a5
        end if
        syscall
}

macro read fd, buf, cnt             { sys SYSREAD,   fd, buf, cnt }
macro write fd, buf, cnt            { sys SYSWRITE,  fd, buf, cnt }
macro exit code                     { sys SYSEXIT,   code }

macro socket domain, type, protocol { sys SYSSOCK,       domain, type, protocol }
macro setsockopt sockfd, level,   \
                 optname, optval, \
                 optlen             { sys SYSSETSOCKOPT, sockfd, level, optname, optval, optlen }
macro bind sockfd, addr, addrlen    { sys SYSBIND,       sockfd, addr, addrlen }
macro listen sockfd, backlog        { sys SYSLISTEN,     sockfd, backlog }
macro accept sockfd, addr, addrlen  { sys SYSACCEPT,     sockfd, addr, addrlen }
macro close fd                      { sys SYSCLOSE,      fd }

;; ┌─────────┐
;; │ Logging │
;; └─────────┘

macro log prefix, fd, [args] {
        common
        local message, message_len

        jmp @f

message:
        db args
        message_len = $ - message

@@:
        write fd, prefix, prefix#_len
        write fd, message, message_len
}

macro info  [args] { common log info_prefix,    STDOUT, args }
macro warn  [args] { common log warning_prefix, STDOUT, args }
macro error [args] { common log error_prefix,   STDERR, args }

;; ┌───────┐
;; │ Entry │
;; └───────┘

segment readable executable
entry main

main:
        write STDOUT, hero, hero_len
        write STDOUT, version, version_len

        info "Creating socket...", 10
        socket AF_INET, SOCK_STREAM, TCP_IP
        cmp rax, 0
        jl err_socket_creation
        mov [sockfd], rax
        info "Socket successfully created.", 10

        setsockopt [sockfd], SOL_SOCKET, SO_REUSEADDR, optval, 4

        info "Binding socket...", 10
        mov word  [servaddr.sin_family], AF_INET
        mov word  [servaddr.sin_port],   PORT
        mov dword [servaddr.sin_addr],   INADDR_ANY
        bind [sockfd], servaddr.sin_family, servaddr.size
        cmp rax, 0
        jl err_socket_bind
        info "Socket successfully bound.", 10

        info "Listening on port 6969...", 10        ;; Hey! .`>()<´.
        listen [sockfd], MAX_CONN
        cmp rax, 0
        jl err_socket_listen

next_request:
        mov dword [cliaddr_len], servaddr.size
        accept [sockfd], cliaddr.sin_family, cliaddr_len
        info "New request. Accepting...", 10
        cmp rax, 0
        jl err_socket_accept
        mov [connfd], rax
        info "Connection accepted.", 10

        read      [connfd], reqbuf,  REQ_MAX
        write     [connfd], headers, headers_len
        write     [connfd], body,    body_len
        close     [connfd]
        mov qword [connfd], -1
        jmp next_request

err_socket_creation:
        error "Could not create socket.", 10
        exit EXIT_FAILURE

err_socket_bind:
        error "Could not bind socket.", 10
        close [sockfd]
        exit EXIT_FAILURE

err_socket_listen:
        error "Listen failed.", 10
        close [sockfd]
        exit EXIT_FAILURE

err_socket_accept:
        error "Failed to accept connection.", 10
        close [sockfd]
        exit EXIT_FAILURE

;; ┌──────┐
;; │ Data │
;; └──────┘

segment readable writeable

struc sockaddr_in {
        .sin_family dw ?
        .sin_port   dw ?
        .sin_addr   dd ?
        .sin_zero   dq ?
        .size = $ - .sin_family
}

servaddr sockaddr_in
cliaddr  sockaddr_in
cliaddr_len dd servaddr.size

sockfd dq -1
connfd dq -1
optval dd 1

body db "<h1>Eu te amo, Ellen &lt;3</h1>", 10
body_len = $ - body

headers:
        db "HTTP/1.1 200 OK", 13, 10
        db "Content-Type: text/html; charset=utf-8", 13, 10
        db "Connection: close", 13, 10
        db 13, 10
headers_len = $ - headers

reqbuf rb REQ_MAX

hero db "Website", 32
hero_len = $ - hero

version db "v1.0", 10
version_len = $ - version

info_prefix db "INFO: "
info_prefix_len = $ - info_prefix

warning_prefix db "WARNING: "
warning_prefix_len = $ - warning_prefix

error_prefix db "ERROR: "
error_prefix_len = $ - error_prefix
