# GOU São Miguel Arcanjo · App de álbum de figurinhas

## O que é
App gratuito para o GOU São Miguel Arcanjo (Grupo de Oração Universitário), que se reúne na UTFPR, campus Cornélio Procópio. Encontro padrão: terça, 17h40. Instagram: @gou_saomiguelarcanjo. Álbum de figurinhas inspirado no app da Coca-Cola na Copa, para o pessoal do grupo (cerca de 30 pessoas). Responsável pelo app: eu (quem está falando com o Claude).

## Opção escolhida
OPÇÃO 2 (álbum deitado como o da Copa: capa, folha de rosto, 2 páginas por folha, página que vira de verdade, zoom, contracapa). A opção 1 (carrossel) foi DESCARTADA.

## Restrições
- 100% gratuito. Código no GitHub; hospedagem na Vercel (ligada ao GitHub) ou GitHub Pages; dados no Supabase (região São Paulo).
- Funciona pelo navegador, com "Adicionar à tela inicial" (sem loja de apps).
- Entrada: código do grupo (só no primeiro acesso, divulgado no WhatsApp) + nome + PIN de 4 números. PIN guardado protegido (bcrypt). 5 erros = trava 15 minutos. Nomes repetidos pedem sobrenome ou apelido.
- Não inventar números, depoimentos, logos ou funcionalidades.
- Autorização obrigatória de quem aparece em foto de figurinha.
- Guardar só o necessário (nome, PIN protegido e progresso) e permitir apagar a conta.
- Supabase gratuito pausa após 7 dias sem uso: um despertador diário pelo GitHub Actions resolve.

## Identidade visual (manual da marca, usar as cores literalmente)
- Azul Arcanjo #03115A (principal escura), Azul Posca #253690, Azul Escuro #09142E, Amarelo Claro #ECE4CB (papel), Dourado Iluminação #F2C454, Cinza Claro #F9F9F9. Também no manual: Azul Marinho #000080, Azul Vívido #054BE7, Azul Claro #0E8DF9, Roxo Quaresmal #3C0145 (sazonal).
- Fonte do logotipo (fixa): Chau Philomene. Títulos: Anton. Manuscrito: Caveat. Textos de apoio: o manual sugere Courier Prime, Cutive, Roboto ou Montserrat.
- Estilo do Instagram: papel rasgado, fita adesiva, letras condensadas grandes, frases manuscritas, textura de papel, respingos de spray.
- Logo: asas formando um coração com uma espada no meio. Arquivo real: PNG branco com fundo transparente (ainda não está no app; hoje aparece um círculo "logo").
- Caneta vermelha das notas manuscritas: aprovada, mas não está no manual.

## Materiais aprovados
- Capa: tecido azul com trama, costura tracejada dourada, título prensado no tecido (sem tinta), detalhes dourados em hot stamping.
- Páginas: papel creme com textura (trocar pela textura real quando chegar).
- Barra de abas: tecido costurado, flutuante, aba ativa dourada com pontinho, botão central do pacotinho dourado fosco.
- Pacotinho: papel impresso fosco, azul, lacre serrilhado, etiqueta com código de barras, sem brilho.
- Uma nota manuscrita por página, em caneta vermelha, embaixo do título.

## Regras de visual
- Sem "cara de IA": nada de grades simétricas e cartões lisos iguais. Figurinhas meio tortas, tamanhos variados, fita.
- Luz e brilho só em douradas, prateadas, holográfica e no momento da especial no pacotinho.
- REJEITADOS: parallax, emborrachado na capa, excesso de rabiscos, pacotinho plástico refletivo, liquid glass nas abas.
- Cada temporada terá layout, estilo de figurinha e FUNDO de figurinha próprios (as históricas aparecem misturadas na mão e no pacotinho).

## Telas e dinâmicas (opção 2)
1. Login: card dourado cai; nome; PIN com teclado; ao entrar, voa com confete e som.
2. Início: "São Miguel / arcanjo", figurinhas na mão, cartão de papel rasgado do próximo encontro (dia grande, horário ao lado, linha tracejada, local com ícone). Tocar no "X de 24" abre a estante. Arrastar figurinha para cima = colar; para baixo = oferecer repetida na troca; gesto errado faz tremer e voltar.
3. Álbum: páginas por tema. Espaço vazio mostra SÓ O NÚMERO (surpresa). Figurinha colada mostra o nome embaixo. Formatos em pé e deitados FIXOS: a figurinha é igual na mão, no pacotinho, no papel de proteção e no espaço.
4. Estante (botão de livros no topo do álbum): lombadas numa prateleira; tocar tira o álbum, mostra a capa e um cartão com progresso; "Abrir álbum". Temporada atual = "em andamento"; antigas = "anterior" (continuam aceitando colagem e troca); próxima = tracejada "em breve".
5. Colar: figurinha no papel de proteção (verso); puxar o canto para descolar; levar até o espaço (pisca dourado); pousa levantada; deslizar o dedo UMA vez de ponta a ponta para colar. Botão "Guardar".
6. Verso da figurinha = papel com "GOU" impresso + embaixo "nº X" e o nome.
7. Pacotinho: cai na tela; arrastar a bolinha rasga devagar; puxar figurinhas para cima uma por uma; cada uma sai mostrando SÓ O VERSO; TOCAR para virar e revelar; a dourada (especial) vem por último, com raios e confete ao revelar.
8. Ganhar (o núcleo decide toda semana): presença no encontro pelo QR (0, 1 ou 2 pacotinhos, uma vez por encontro, só com encontro aberto); desafio da semana (ligado ou não, vale pacotinho ou não); quiz do dia (ligado ou não, vale pacotinho ou não). Limite: 2 pacotinhos por dia (editável). "+1 pacotinho" dado pelo núcleo não conta no limite.
9. Trocas: só repetidas; o app sugere cruzando repetidas e faltantes; propõe para uma pessoa; ela aceita ou recusa arrastando; troca feita nos dois lados ao mesmo tempo, conferindo que as duas ainda têm; repetida fica reservada enquanto pendente; proposta expira em 3 dias; vale entre temporadas diferentes; opção "dourada só troca por dourada".
10. Área do núcleo (PIN próprio; no protótipo 0000): Encontro (próximo encontro editável: toda semana ou só o próximo, local é texto livre; presença com abrir/encerrar, QR e contagem), Figurinhas (número, página, tipo, FORMATO em pé ou deitada, imagem, autorização; nome opcional = "espaço reservado", que não sai no pacotinho; nunca apagar, só arquivar), Semana (regras da semana), Membros (resetar PIN, dar pacotinho), Backup.

## Temporadas
- Vários álbuns ao longo do tempo (por exemplo, por semestre), cada um com visual próprio.
- Situações: rascunho, atual, anterior (continua viva) e encerrada.
- Figurinhas históricas podem vir no pacotinho (chance editável, começa em 10% por figurinha).
- Chance da dourada: rara, começa em 5% por figurinha (editável). Figurinhas por pacotinho: 3.

## Dados
- Código do app (GitHub/Vercel) separado dos dados (Supabase): atualizar o app não apaga ninguém.
- Cada figurinha tem código fixo (id), mesmo se mudar de página ou número.
- Todas as regras (sorteio, limite, QR, trocas, colagem) rodam no servidor, em funções do Supabase. O celular não decide nada.
- Quantidade de figurinhas não é fixa: vai aumentar com o tempo.

## Pendências
- Arquivo da logo dentro do app (PNG branco transparente; versão azul para fundos claros).
- Texturas reais de papel.
- Lista de figurinhas da temporada 1, nome da nº 3 e textos das notas manuscritas.
- Imagens das figurinhas, com autorização.
- Escolher o visual novo da estante (A, B, C ou D).
- Rodada de estética (ver "Mudanças estéticas").
