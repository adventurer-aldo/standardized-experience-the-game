extends QuestionImporter
## Subject 35 (F2Exame): exame de Fisiologia 2 de 20/11/2026 (paginas 2, 4, 6, 9 e 10), 28 questions.

const SUBJECT_ID := 35
const BASE_TAGS := []

func get_subject_id() -> int:
	return SUBJECT_ID

func get_base_tags() -> Array:
	return BASE_TAGS

func get_sections() -> Array:
	return SECTIONS

const SECTIONS := [
	{
		"tags": ["exame", "equilibrio acido-base"],
		"questions": [
			{"key": "ac001", "q": "Em equilíbrio ácido-base, que tipo de ácido se dissocia rapidamente e liberta grandes quantidades de H+ em solução?",
				"a": [["Ácido forte", "Ácidos fortes"]]},
			{"key": "ac002", "q": "Que sistema tampão é mais importante em líquido intracelular?",
				"a": [["Proteínas", "Proteína", "Tampão de proteínas", "Sistema tampão de proteínas", "Tampão proteico", "Sistema proteico"]]},
			{"key": "ac003", "q": "Em que líquidos corporais, além de líquido tubular renal, sistema tampão fosfato tem papel importante?",
				"a": [["Líquidos intracelulares", "Líquido intracelular"]]},
			{"key": "ac004", "q": "Julga cada afirmação sobre ácidos, bases e H+ em líquidos corporais?",
				"type": "choice", "params": ["strict"],
				"a": [["Concentração de H+ em líquidos corporais mantém-se normalmente em nível baixo"],
					["Maioria de ácidos e bases em líquido extracelular envolvidos em regulação ácido-base normal são ácidos e bases fracos"]],
				"wrong": [["Ácido fraco dissocia-se rapidamente e liberta grandes quantidades de H+ em solução"],
					["Ácido forte dissocia-se menos, por isso liberta H+ com menos vigor"]],
				"p": ["ac001"]},
			{"key": "ac005", "q": "Julga cada afirmação sobre sistemas tampão de líquidos corporais?",
				"type": "choice", "params": ["strict"],
				"a": [["Sistema tampão de líquidos corporais responde em fracção de segundo, minimizando alterações"],
					["Quando concentração de H+ diminui, reacção tende para direita e H+ é dissociado de tampão"]],
				"wrong": [["Sistema tampão de bicarbonato é tampão intracelular mais importante"],
					["Sistema tampão fosfato tem papel importante em tamponamento de líquido tubular renal e de líquidos extracelulares"]],
				"p": ["ac002", "ac003"]},
			{"key": "ac006", "q": "Qual ácido não é tamponado eficazmente por HCO3- extracelular?",
				"type": "choice",
				"a": [["Ácido carbónico", "Ácido carbônico", "H2CO3"]],
				"wrong": [["Ácido fosfórico"], ["Ácido láctico"], ["Ácido sulfúrico"], ["Ácido b-hidroxibutírico", "Ácido beta-hidroxibutírico"]]}
		]
	},
	{
		"tags": ["exame", "respiratorio"],
		"questions": [
			{"key": "rs001", "q": "Em controle respiratório, que grupo de neurónios gera principalmente ritmo básico respiratório?",
				"a": [["Grupo respiratório dorsal", "Grupo dorsal", "Grupo respiratório dorsal de neurónios", "Grupo dorsal de neurónios"]]},
			{"key": "rs002", "q": "Em fisiologia respiratória, capacidade residual funcional = {_} + {_}", "params": ["gap"],
				"a": [["Volume de reserva expiratório", "VRE"], ["Volume residual", "VR"]]},
			{"key": "rs003", "q": "Qual é volume residual de paciente com capacidade residual funcional de 3L e volume de reserva expiratório de 1,5L?",
				"a": [["1,5L", "1,5 litros", "1500mL", "1500ml"]],
				"p": ["rs002"]},
			{"key": "rs004", "q": "Julga cada afirmação sobre regulação respiratória de equilíbrio ácido-base e controle de respiração?",
				"type": "choice", "params": ["strict"],
				"a": [["Regulação respiratória de equilíbrio ácido-base é segunda linha de defesa contra distúrbios ácido-base, por controle de CO2 em líquido extracelular pelos pulmões"],
					["Quando CO2 aumenta, H2CO3 e H+ aumentam, diminuindo pH de líquido extracelular"]],
				"wrong": [["Com diminuição de CO2 e aumento de pH, hemoglobina liberta mais oxigénio com facilidade em tecidos"],
					["Quanto mais ácida hemoglobina, mais se combina com CO2, deslocando grande parte de CO2 em forma carbamino de sangue"],
					["Ritmo básico respiratório é gerado principalmente em grupo respiratório ventral de neurónios"],
					["Quimiorreceptores periféricos são ativados por redução de conteúdo total de O2 ligado à hemoglobina, sendo insensíveis às variações de PO2 arterial dissolvida em plasma"]],
				"p": ["rs001"]}
		]
	},
	{
		"tags": ["exame", "renal"],
		"questions": [
			{"key": "rn001", "q": "Que classe de diurético é furosemida?",
				"a": [["Diurético de ansa", "Diuréticos de ansa", "Diurético de alça", "Diuréticos de alça"]]},
			{"key": "rn002", "q": "Que classe de diurético actua em túbulos distais iniciais, bloqueando co-transportador de sódio e cloreto de membrana luminal?",
				"a": [["Diurético tiazídico", "Diuréticos tiazídicos", "Tiazídico", "Tiazídicos", "Tiazida", "Tiazidas"]]},
			{"key": "rn003", "q": "Homem de 26 anos com febre de 39°C, frequência cardíaca de 140bpm e pressão arterial de 100/55mmHg, sem sudorese, com mucosas secas e desorientação, após turno de 10 horas sob calor sem ingerir líquidos e com rins previamente normais, que níveis hormonais descrevem sua condição em comparação com normal?",
				"type": "choice",
				"a": [["ADH elevado, renina elevada, angiotensina II elevada, aldosterona elevada"]],
				"wrong": [["ADH elevado, renina baixa, angiotensina II elevada, aldosterona baixa"],
					["ADH elevado, renina elevada, angiotensina II baixa, aldosterona baixa"],
					["ADH baixo, renina baixa, angiotensina II baixa, aldosterona baixa"],
					["ADH baixo, renina elevada, angiotensina II baixa, aldosterona elevada"]]},
			{"key": "rn004", "q": "Que segmento de néfron é principal local de reabsorção de magnésio em condições normais?",
				"type": ["open", "choice"],
				"a": [["Ramo ascendente de alça de Henle", "Ramo ascendente da alça de Henle", "Ramo ascendente espesso"]],
				"wrong": [["Túbulo proximal"], ["Ramo descendente de alça de Henle", "Ramo descendente da alça de Henle"], ["Túbulo contorcido distal"], ["Ductos coletores"]]},
			{"key": "rn005", "q": "Em indivíduo desidratado com rins normais e níveis elevados de ADH, que segmento de néfron reabsorve menor quantidade de água?",
				"a": [["Ramo ascendente espesso de alça de Henle", "Ramo ascendente espesso da alça de Henle", "Ramo ascendente de alça de Henle", "Ramo ascendente da alça de Henle"]]}
		]
	},
	{
		"tags": ["exame", "renal", "reprodutor masculino"],
		"questions": [
			{"key": "rp001", "q": "Que divisão de sistema nervoso autónomo promove erecção durante estimulação sexual?",
				"a": [["Parassimpático", "Sistema parassimpático", "Parassimpática", "Divisão parassimpática"]]},
			{"key": "rp002", "q": "Julga cada afirmação sobre furosemida, espermatozoide e impulsos simpáticos em estimulação sexual?",
				"type": "choice", "params": ["strict"],
				"a": [["Espermatozoide retirado de túbulos seminíferos e de porções iniciais de epidídimo não é móvel e não pode fertilizar óvulo"]],
				"wrong": [["Furosemida é diurético tiazídico que actua em túbulos distais iniciais, bloqueando co-transportador de sódio e cloreto de membrana luminal de células tubulares"],
					["Impulsos simpáticos durante estimulação sexual, além de promover erecção, induzem secreção mucosa por glândulas uretrais e bulbouretrais"]],
				"p": ["rn001", "rn002", "rp001"]}
		]
	},
	{
		"tags": ["exame", "circulacao"],
		"questions": [
			{"key": "cv001", "q": "Em fisiologia cardíaca, como se chama resistência arterial, ou pressão aórtica, contra a qual ventrículo deve exercer força contrátil para ejectar sangue?",
				"a": [["Pós-carga", "Pos-carga", "Pós carga"]]},
			{"key": "cv002", "q": "Julga cada afirmação sobre fisiologia cardíaca e choque neurogénico?",
				"type": "choice", "params": ["strict"],
				"a": [["Por lei de Frank-Starling, expansão de pré-carga otimiza sobreposição sarcomérica, potencializando força de contração e ejecção ventricular"],
					["Em sístole isovolumétrica, despolarização ventricular eleva pressão intracavitária sem alteração de VDF, contida por colapso passivo de valvas AV pós-B1"],
					["Choque neurogénico colapsa débito cardíaco porque venodilatação simpático-lítica anula pressão média de enchimento sistémico e enchimento ventricular"]],
				"wrong": [["Pré-carga ventricular é definida como resistência arterial, pressão aórtica, que ventrículo deve vencer para ejectar sangue"]],
				"p": ["cv001"]},
			{"key": "cv003", "q": "Em ciclo cardíaco, que fase de diástole ventricular começa com abertura de valvas atrioventriculares, logo após relaxamento isovolumétrico?",
				"type": ["open", "choice"],
				"a": [["Enchimento rápido", "Enchimento ventricular rápido", "Enchimento rápido ventricular"]],
				"wrong": [["Contração atrial"], ["Ejecção reduzida"], ["Contração isovolumétrica", "Contração isovolúmica"]]}
		]
	},
	{
		"tags": ["exame", "sistema digestivo"],
		"questions": [
			{"key": "dg001", "q": "Após tratamento com análogo de pilocarpina que aumenta muito fluxo salivar, que alterações de eletrólitos salivares têm maior probabilidade de ocorrer?",
				"type": "choice",
				"a": [["Aumento de sódio, diminuição de potássio", "Aumento de Na+, diminuição de K+"]],
				"wrong": [["Aumento de sódio, diminuição de cloreto", "Aumento de Na+, diminuição de Cl-"],
					["Diminuição de sódio, aumento de cloreto", "Diminuição de Na+, aumento de Cl-"],
					["Diminuição de sódio, aumento de potássio", "Diminuição de Na+, aumento de K+"]]},
			{"key": "dg002", "q": "Que recomendação dietética dar a estudante de 24 anos com síndrome viral intestinal aguda e intolerância a laticínios de início recente, sem intolerância prévia a produtos lácteos?",
				"type": "choice",
				"a": [["Evitar temporariamente consumo de laticínios", "Evitar temporariamente laticínios"]],
				"wrong": [["Evitar permanentemente consumo de frutas"], ["Nenhuma recomendação dietética"], ["Evitar permanentemente consumo de laticínios"], ["Evitar temporariamente consumo de frutas"]]},
			{"key": "dg003", "q": "Qual evento não tem probabilidade de ocorrer durante vômito?",
				"type": "choice",
				"a": [["Abertura de glote"]],
				"wrong": [["Antiperistaltismo"], ["Abertura de esfíncter esofágico inferior"], ["Respiração profunda"], ["Contração de diafragma"]]},
			{"key": "dg004", "q": "Qual reflexo provoca necessidade de defecar quando duodeno sofre estiramento?",
				"type": ["open", "choice"],
				"a": [["Duodenocólico", "Reflexo duodenocólico", "Duodeno-cólico"]],
				"wrong": [["Enterogástrico"], ["Retoesfincteriano"], ["Intestino-intestinal"]]},
			{"key": "dg005", "q": "Em condições fisiológicas normais, que parte de vilosidade intestinal tem menor pressão de oxigénio?",
				"a": [["Ponta", "Ápice", "Extremidade", "Ponta de vilosidade", "Ápice de vilosidade"]]},
			{"key": "dg006", "q": "Que mecanismo explica pressão de oxigénio mais baixa em ponta de vilosidade intestinal?",
				"a": [["Troca em contracorrente", "Contracorrente", "Troca contracorrente", "Troca de oxigénio em contracorrente"]],
				"p": ["dg005"]},
			{"key": "dg007", "q": "Em que segmento de intestino delgado sais biliares têm maior probabilidade de ser absorvidos por transporte activo?",
				"a": [["Íleo terminal", "Íleo distal", "Íleo", "Ileo terminal"]]}
		]
	},
	{
		"tags": ["exame", "neurofisiologia"],
		"questions": [
			{"key": "nv001", "q": "Disfunção de qual área do cérebro causa atetose?",
				"type": ["open", "choice"],
				"a": [["Globo pálido", "Globus pallidus"]],
				"wrong": [["Putame"], ["Subtálamo"], ["Substância negra"]]}
		]
	}
]
