# Trabalho 2: Simulação de Multidões (Crowd Simulation)

## Equipe
- Ricardo Moreira Gomes

---

## Descrição do Projeto

> Este projeto foi desenvolvido como parte da disciplina *Animação Computadorizada* (Pesquisa Aplicada) com o objetivo de investigar e implementar, na prática, técnicas de **simulação de multidões** em um motor de jogo. O protótipo simula o comportamento coletivo de dezenas de agentes autônomos em um ambiente 3D, combinando navegação global, desvio local de colisões (RVO), formação de grupos com líderes e seguidores, e um sistema de **contágio emocional** que propaga o medo entre os agentes quando um evento de perigo é detectado.

---

## Estrutura do Projeto

O projeto consiste em uma cena principal (`crowd_simulation.tscn`) que orquestra a simulação, além dos scripts que definem o comportamento individual dos agentes, dos grupos e dos pontos de atividade.

| Arquivo | Descrição |
|----------------------|------------------------------------------------------------|
| `crowd_simulation.tscn` | Cena principal com o ambiente, `NavigationRegion3D`, câmera, luz e HUD. |
| `crowd_simulation.gd` | Controla o ciclo da simulação: spawn/remoção de agentes, alternância de modos (Ambientação, Grupos, Pânico), HUD e disparo de incidentes aleatórios. |
| `crowd_agent.gd` | Cérebro do agente individual: máquina de estados (IDLE, WALK, FOLLOW, FLEE, TALK, ACTIVITY), cálculo de medo/contágio, navegação via `NavigationAgent3D` e controle de animações. |
| `activity_spot.gd` | Pontos de interação no cenário (ex: bancos, mesas) que os agentes podem ocupar para realizar atividades específicas. |
| `personagem.glb` | Modelo do agente (glTF Binary) com esqueleto e animações de Idle, Walk, Run, etc. |

---

## Informações Técnicas

- **Engine:** Godot Engine 4.x
- **Linguagem:** GDScript
- **Navegação:** `NavigationRegion3D` + `NavigationAgent3D` (com *avoidance* RVO ativado)
- **Plataforma-alvo:** Desktop (Windows / Linux / macOS)

---

## Pipeline de Simulação

| Etapa | O que foi feito |
|-------|-----------------|
| Navegação Global | O ambiente 3D é marcado com um `NavigationRegion3D` para gerar a malha de navegação. Cada agente possui um `NavigationAgent3D` para calcular caminhos até os destinos. |
| Desvio Local (RVO) | O *avoidance* do `NavigationAgent3D` é ativado, permitindo que os agentes se desviem uns dos outros de forma recíproca em tempo real, sem colisões. |
| Máquina de Estados (FSM) | Cada agente possui 6 estados: `IDLE`, `WALK`, `FOLLOW`, `FLEE`, `TALK` e `ACTIVITY`. As transições são controladas por timers, distância a líderes/parceiros e níveis de medo. |
| Formação de Grupos | Líderes são designados e seguidores recebem um *offset* aleatório ao redor do líder. O líder espera se o grupo se dispersar além de um raio limite. |
| Contágio Emocional (Pânico) | Cada agente possui uma variável `fear` (0 a 1). Ao presenciar outro agente em fuga, o medo aumenta até ultrapassar um limiar, disparando o estado `FLEE`. O medo decai com o tempo. |
| Atividades e Interação | Agentes podem buscar `ActivitySpot`s no cenário para realizar animações específicas (ex: consertar, interagir). Também podem iniciar conversas (`TALK`) com outros agentes parados nas proximidades. |

---

## Modos de Simulação

| Modo | Descrição |
|----------|-----------|
| `AMBIENT` | População variada de agentes caminhando e realizando atividades de forma independente. |
| `GROUPS` | Além dos agentes independentes, são formados grupos com líderes e seguidores que se deslocam juntos. |
| `PANIC` | Incidentes aleatórios são disparados em intervalos regulares, gerando marcadores de perigo e ativando o contágio de medo entre os agentes. |

---

## Controles

| Entrada | Ação |
|---------------------------|-----------------------------------------------------|
| `Clique` (Mouse Esq.) | Dispara um alarme de perigo no ponto clicado (raycast no chão), assustando os agentes próximos. |
| `1` | Muda para o modo `AMBIENT`. |
| `2` | Muda para o modo `GROUPS`. |
| `3` | Muda para o modo `PANIC`. |
| `Seta para Cima` | Adiciona um lote de novos agentes à simulação. |
| `Seta para Baixo` | Remove um agente da simulação. |
| `Espaço` | Alterna o *avoidance* (desvio RVO) entre ligado/desligado. |
| `I` | Alterna a visibilidade dos indicadores de estado no chão dos agentes. |

---

## Checklist de Requisitos (conforme enunciado)

- [x] Pesquisa sobre o tópico de **Simulação de Grupos (Crowds)** na tabela de tópicos;
- [x] Levantamento do estado da arte (artigos de Reynolds, Musse & Thalmann, Yang et al., etc.);
- [x] Levantamento do estado da técnica (ferramentas como Godot Navigation, RVO);
- [x] Protótipo funcional em um motor de jogo (Godot) aplicando a técnica;
- [x] Apresentação com Introdução, Pesquisa, Metodologia, Resultados e Considerações Finais.

---

## Resultados e Desempenho

| Métrica | Valor |
|---------|-------|
| Agentes simultâneos (modo Pânico) | ~450 agentes a 30 FPS (em hardware de teste) |
| Raio de contágio de medo | 4 metros |
| Decaimento do medo | 0.15 por segundo (recuperação total em ~6.6s) |
| Limiar de pânico | 0.5 (50% de medo acumulado) |

> **Nota sobre otimização:** O protótipo utiliza materiais estáticos compartilhados por estado (`static var _materials`) para reduzir *draw calls*, e a checagem de contágio é executada de forma assíncrona (a cada 0.25s por agente), aliviando o custo de CPU.

---

## Limitações e Trabalhos Futuros

- **Custo do contágio:** A checagem de vizinhos é O(N²) no pior caso. Para milhares de agentes, seria necessário um *spatial hashing* ou *grid* espacial.
- **Modelos macroscópicos:** O protótipo não utiliza modelos de fluido (*Continuum Crowds*), o que pode gerar *local minima* em passagens estreitas.
- **Transições de animação:** O uso de `AnimationPlayer` simples (sem `AnimationTree` ou *BlendSpace*) limita a suavidade das transições entre andar e correr.

---

## Referências

YANG, S.; LI, T.; GONG, X.; PENG, B.; HU, J. A review on crowd simulation and modeling. Graphical Models, [S. l.], v. 111, art. 101081, 2020. DOI: 10.1016/j.gmod.2020.101081. Disponível em: https://www.sciencedirect.com/science/article/pii/S1524070320300242. Acesso em: 1 dez. 2026.

KHAN, S.; DENG, Z. Agent-based crowd simulation: an in-depth survey of determining factors for heterogeneous behavior. The Visual Computer, [S. l.], v. 40, n. 7, p. 4993-5004, jul. 2024. DOI: 10.1007/s00371-024-03503-2. Disponível em: https://doi.org/10.1007/s00371-024-03503-2. Acesso em: 1 dez. 2026.

KWIATKOWSKI, A. et al. A Survey on Reinforcement Learning Methods in Character Animation. Computer Graphics Forum, [S. l.], v. 41, p. 613-639, 2022. DOI: 10.1111/cgf.14504. Disponível em: https://doi.org/10.1111/cgf.14504.

MUSSE, S. R.; CASSOL, V. J.; THALMANN, D. A history of crowd simulation: the past, evolution, and new perspectives. The Visual Computer, [S. l.], v. 37, n. 12, p. 3077-3092, 2021. DOI: 10.1007/s00371-021-02252-w. Disponível em: https://doi.org/10.1007/s00371-021-02252-w. Acesso em: 1 dez. 2026.

REYNOLDS, C. W. Flocks, herds and schools: a distributed behavioral model. ACM SIGGRAPH Computer Graphics, New York, v. 21, n. 4, p. 25-34, jul. 1987. DOI: 10.1145/37402.37406. Disponível em: https://doi.org/10.1145/37402.37406. Acesso em: 1 dez. 2026.

REYNOLDS, C. W. Steering behaviors for autonomous characters. In: GAME DEVELOPERS CONFERENCE, 1999, [S. l.]. Proceedings [...]. [S. l.: s. n.], 1999. p. 763-782.

THALMANN, D.; MUSSE, S. R. Crowd Simulation. London: Springer, 2007. (Computer Science). ISBN 978-1-84628-825-8. Disponível em: https://books.google.com.br/books?id=-aY5V-ykawcC. Acesso em: 1 dez. 2026.

TREUILLE, A.; COOPER, S.; POPOVIĆ, Z. Continuum crowds. In: ACM SIGGRAPH, 2006, Boston. ACM SIGGRAPH 2006 Papers. New York: ACM, 2006. p. 1160-1168. DOI: 10.1145/1179352.1142008. Disponível em: https://doi.org/10.1145/1179352.1142008. Acesso em: 1 dez. 2026.

VAN DEN BERG, J.; LIN, M.; MANOCHA, D. Reciprocal velocity obstacles for real-time multi-agent navigation. In: IEEE INTERNATIONAL CONFERENCE ON ROBOTICS AND AUTOMATION (ICRA), 2008, Pasadena. Proceedings [...]. Piscataway: IEEE, 2008. p. 1928-1935. DOI: 10.1109/ROBOT.2008.4543489. Disponível em: https://doi.org/10.1109/ROBOT.2008.4543489. Acesso em: 1 dez. 2026.

VAN DEN BERG, J.; GUY, S.; LIN, M.; MANOCHA, D. Reciprocal n-Body Collision Avoidance. In: SPRINGER TRACTS IN ADVANCED ROBOTICS. Berlin: Springer, 2011. v. 70, p. 3-19. ISBN 978-3-642-19456-6. DOI: 10.1007/978-3-642-19457-3_1. Disponível em: https://doi.org/10.1007/978-3-642-19457-3_1. Acesso em: 1 dez. 2026.

MUSSE, S. R.; THALMANN, D. A model of human crowd behavior: group inter-relationship and collision detection analysis. In: THALMANN, D.; VAN DE PANNE, M. (ed.). Computer Animation and Simulation ’97. Vienna: Springer, 1997. (Eurographics). DOI: 10.1007/978-3-7091-6874-5_3. Disponível em: https://doi.org/10.1007/978-3-7091-6874-5_3. Acesso em: 1 dez. 2026.

QUATERNIUS. Universal Animation Library. Godot Asset Store. Licença CC0 1.0. Disponível em: https://store.godotengine.org/asset/quaternius/universal-animation-library/. Acesso em: 1 dez. 2026.

GODOT ENGINE. Godot Engine documentation: stable. [S.l.]: Godot Engine, 2026. Disponível em: https://docs.godotengine.org/en/stable/. Acesso em: 1 dez. 2026.

ADOBE. Mixamo. Disponível em: https://www.mixamo.com. Acesso em: 1 dez. 2026.

---

## Link para a Build

🔗 https://rikmgomes.itch.io/tgb-crowd-agent-simulation?secret=sC8UlATM3qGJ24vMhnP4qOCEauw