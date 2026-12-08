---------------------------- MODULE EscritaView1 ----------------------------
(***************************************************************************)
(* Teoria da Computacao - modelagem formal em TLA+                         *)
(*                                                                         *)
(* Programa modelado: codigo-original/main14.2.js e worker14.2.js          *)
(*                                                                         *)
(* Propriedade verificada:                                                 *)
(*   "Apenas um worker por vez deve acessar view[1] para escrita."         *)
(*                                                                         *)
(* Semantica adotada para as primitivas atomicas:                          *)
(*  - Atomics.wait(view, 0, 0) NAO e um lock. E uma guarda sobre view[0]:  *)
(*    se view[0] = 0 o worker e suspenso; se nao, a chamada retorna na     *)
(*    hora. Comparar e suspender acontecem num unico passo atomico.        *)
(*  - Atomics.notify(view, 0, n) NAO entrega posse de nada. Apenas acorda  *)
(*    ate n workers suspensos em view[0], escolhidos de forma nao          *)
(*    deterministica; quem acorda simplesmente continua executando.        *)
(*                                                                         *)
(* Por isso cada agente e descrito por estados explicitos (seu contador    *)
(* de programa) e o modelo NAO impoe exclusividade em lugar nenhum: a      *)
(* exclusividade e justamente o que se quer verificar.                     *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANT Workers   \* os workers criados em main14.2.js (linhas 4-12)

ASSUME Workers # {} /\ IsFiniteSet(Workers)

VARIABLES
    view0,   \* valor de view[0], a variavel de sincronizacao (0 ou 1)
    main,    \* proxima instrucao da thread principal (main14.2.js)
    pc       \* pc[w]: proxima instrucao do worker w (worker14.2.js)

vars == <<view0, main, pc>>

(***************************************************************************)
(* Estados da thread principal                                             *)
(*   "postMessage" : vai enviar o buffer aos workers         (linhas 17-25)*)
(*   "incrementa"  : laco view[1] = view[1] + 1              (linhas 26-30)*)
(*   "store1"      : vai executar Atomics.store(view, 0, 1)  (linha 31)    *)
(*   "notify"      : vai executar Atomics.notify(view, 0)    (linha 32)    *)
(*   "fim"         : resta so o setTimeout, que apenas LE view[1]          *)
(*                                                                         *)
(* Estados de cada worker, com o estado logico do enunciado entre []       *)
(*   "inativo"     : ainda nao recebeu o buffer      [nao tenta avancar]   *)
(*   "observando"  : vai executar Atomics.wait (linha 4)                   *)
(*                                                   [observa a condicao]  *)
(*   "bloqueado"   : suspenso dentro do Atomics.wait [bloqueado]           *)
(*   "liberado"    : saiu do wait e vai executar Atomics.store(view,0,0)   *)
(*                   (linha 5)              [executando apos o desbloqueio]*)
(*   "escrevendo"  : no laco view[1] = view[1] - 1 (linhas 7-11)           *)
(*                                          [executando apos o desbloqueio]*)
(*   "restaurando" : vai executar Atomics.store(view,0,1) (linha 12)       *)
(*                                          [pode restaurar a condicao]    *)
(*   "notificando" : vai executar Atomics.notify(view,0,1) (linha 13)      *)
(*   "fim"         : terminou o onmessage                                  *)
(***************************************************************************)
EstadosMain   == {"postMessage", "incrementa", "store1", "notify", "fim"}

EstadosWorker == {"inativo", "observando", "bloqueado", "liberado",
                  "escrevendo", "restaurando", "notificando", "fim"}

\* Estado logo apos a linha 16: os 9 workers ja existem e nenhum recebeu
\* o buffer. O SharedArrayBuffer nasce zerado e a linha 16 grava 0 em view[0].
Init ==
    /\ view0 = 0
    /\ main  = "postMessage"
    /\ pc    = [w \in Workers |-> "inativo"]

-----------------------------------------------------------------------------
(* Atomics.notify                                                          *)

Bloqueados == {w \in Workers : pc[w] = "bloqueado"}

Min(a, b) == IF a <= b THEN a ELSE b

\* Atomics.notify(view, 0, n) acorda exatamente min(n, |Bloqueados|)
\* workers suspensos, sem regra sobre QUAIS: serve qualquer subconjunto
\* desse tamanho. A escolha nao deterministica cobre qualquer politica de
\* escolha (inclusive a FIFO). Sem ninguem bloqueado, S so pode ser {}.
Acordaveis(n) ==
    {S \in SUBSET Bloqueados : Cardinality(S) = Min(n, Cardinality(Bloqueados))}

\* Os workers de S saem do Atomics.wait e seguem para a linha 5. Nada e
\* conferido em view[0] e nenhum deles ganha exclusividade. f da o pc dos
\* demais workers depois do passo.
Acorda(S, f) == [w \in Workers |-> IF w \in S THEN "liberado" ELSE f[w]]

-----------------------------------------------------------------------------
(* Thread principal - main14.2.js                                          *)

\* Linhas 17-25: worker.postMessage(buffer) ... worker9.postMessage(buffer).
\* A partir daqui qualquer worker pode receber o buffer.
MainPostMessage ==
    /\ main  = "postMessage"
    /\ main' = "incrementa"
    /\ UNCHANGED <<view0, pc>>

\* Linhas 26-30: laco que soma 90000 em view[1]. Quem escreve aqui e a
\* thread principal, nao um worker. Os workers que ja receberam o buffer
\* podem observar view[0] (= 0) e bloquear enquanto o laco roda.
MainIncrementa ==
    /\ main  = "incrementa"
    /\ main' = "store1"
    /\ UNCHANGED <<view0, pc>>

\* Linha 31: Atomics.store(view, 0, 1)
MainStore1 ==
    /\ main   = "store1"
    /\ view0' = 1
    /\ main'  = "notify"
    /\ UNCHANGED pc

\* Linha 32: Atomics.notify(view, 0). Sem o terceiro argumento, count vale
\* +Infinito: acorda TODOS os bloqueados. Como nunca ha mais que |Workers|
\* bloqueados, n = Cardinality(Workers) tem exatamente o mesmo efeito.
MainNotify ==
    /\ main  = "notify"
    /\ \E S \in Acordaveis(Cardinality(Workers)) : pc' = Acorda(S, pc)
    /\ main' = "fim"
    /\ UNCHANGED view0

-----------------------------------------------------------------------------
(* Workers - worker14.2.js (cada acao vale para um worker w)               *)

\* Linhas 1-3: o onmessage dispara (so depois do postMessage) e o worker
\* cria sua propria visao do buffer.
Recebe(w) ==
    /\ pc[w] = "inativo"
    /\ main # "postMessage"
    /\ pc' = [pc EXCEPT ![w] = "observando"]
    /\ UNCHANGED <<view0, main>>

\* Linha 4: Atomics.wait(view, 0, 0). Compara e suspende num passo so:
\* com view[0] = 0 o worker fica bloqueado; com view[0] # 0 a chamada
\* retorna "not-equal" na hora e o worker segue. O codigo nao testa o
\* valor de retorno. Um worker bloqueado so sai daqui por um notify.
Wait(w) ==
    /\ pc[w] = "observando"
    /\ pc' = [pc EXCEPT ![w] = IF view0 = 0 THEN "bloqueado" ELSE "liberado"]
    /\ UNCHANGED <<view0, main>>

\* Linha 5: Atomics.store(view, 0, 0). E um passo SEPARADO do wait: entre
\* os dois, outros workers podem observar view[0] e passar tambem.
Store0(w) ==
    /\ pc[w] = "liberado"
    /\ view0' = 0
    /\ pc' = [pc EXCEPT ![w] = "escrevendo"]
    /\ UNCHANGED main

\* Linhas 7-11: laco view[1] = view[1] - 1. Enquanto pc[w] = "escrevendo",
\* w esta acessando view[1] para escrita; este passo e o fim do laco.
FimLaco(w) ==
    /\ pc[w] = "escrevendo"
    /\ pc' = [pc EXCEPT ![w] = "restaurando"]
    /\ UNCHANGED <<view0, main>>

\* Linha 12: Atomics.store(view, 0, 1)
Store1(w) ==
    /\ pc[w] = "restaurando"
    /\ view0' = 1
    /\ pc' = [pc EXCEPT ![w] = "notificando"]
    /\ UNCHANGED main

\* Linha 13: Atomics.notify(view, 0, 1): acorda no maximo um bloqueado.
Notify(w) ==
    /\ pc[w] = "notificando"
    /\ \E S \in Acordaveis(1) : pc' = Acorda(S, [pc EXCEPT ![w] = "fim"])
    /\ UNCHANGED <<view0, main>>

-----------------------------------------------------------------------------
(* Especificacao                                                           *)

\* Todos terminaram: o programa acabou. Este passo parado impede que o TLC
\* confunda o fim normal com deadlock; um worker preso para sempre no wait
\* continuaria sendo acusado como deadlock.
Terminou ==
    /\ main = "fim"
    /\ \A w \in Workers : pc[w] = "fim"
    /\ UNCHANGED vars

Next ==
    \/ MainPostMessage \/ MainIncrementa \/ MainStore1 \/ MainNotify
    \/ \E w \in Workers :
          \/ Recebe(w) \/ Wait(w)   \/ Store0(w)
          \/ FimLaco(w) \/ Store1(w) \/ Notify(w)
    \/ Terminou

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------
(* Propriedades                                                            *)

TypeOK ==
    /\ view0 \in {0, 1}
    /\ main  \in EstadosMain
    /\ pc    \in [Workers -> EstadosWorker]

\* PROPRIEDADE DO TRABALHO
\* "Apenas um worker por vez deve acessar view[1] para escrita":
\* se os workers a e b estao escrevendo em view[1] no mesmo estado,
\* entao a e b sao o mesmo worker.
EscritaExclusiva ==
    \A a, b \in Workers :
        (pc[a] = "escrevendo" /\ pc[b] = "escrevendo") => a = b

\* PROPRIEDADE AUXILIAR (verificada no cenario 3)
\* Enquanto a thread principal executa o laco que escreve em view[1]
\* (linhas 26-30), nenhum worker esta escrevendo em view[1].
PrincipalSozinha ==
    main = "incrementa" => \A w \in Workers : pc[w] # "escrevendo"

\* Usado apenas em EscritaView1_notify.cfg (cenario 2). Descarta os estados
\* em que um worker esta prestes a executar Atomics.wait com view[0] = 1,
\* ou seja, os que o deixariam passar direto pelo wait. Sobram so as
\* execucoes em que todo worker de fato bloqueia antes de escrever.
SoPassaQuemBloqueou == \A w \in Workers : pc[w] = "observando" => view0 = 0

=============================================================================
