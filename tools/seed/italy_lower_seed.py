"""Italian Serie C (SC3) and Serie D (SD) club identities for the seed.

Italy's four-tier pyramid (DR-20261225-19, #2587) seeds 60 Serie C clubs in
three regional groups of 20 (Girone A-C) and 162 Serie D clubs in nine regional
groups of 18 (Girone A-I), plus four SD reserve stubs that refill an expelled
U23 side. Squads are synthesised by `tools/seed/pl_snapshot.py`, never licensed.

A row is (display name, abbr, city, stadium, capacity, region tag). The region
tags run north to south: ITA-NW, ITA-LOM, ITA-NE, ITA-EMI, ITA-CEN, ITA-LAZ,
ITA-SUD, ITA-CAL, ITA-ISL. The regional order matches the groups: SC3's first
20 clubs sit in the northern regions, the next 20 in the central regions and
the last 20 in the south; each SD group is one region.
"""

SERIE_C = {
    'Group A': [
        ('Juventus Next Gen', 'JNG', 'Torino', 'Juventus Training Center', 3000, 'ITA-NW'),
        ('Pro Vercelli', 'PVC', 'Vercelli', 'Stadio Silvio Piola', 5500, 'ITA-NW'),
        ('Novara', 'NOV', 'Novara', 'Stadio Silvio Piola', 17796, 'ITA-NW'),
        ('Alessandria', 'ALE', 'Alessandria', 'Stadio Giuseppe Moccagatta', 8000, 'ITA-NW'),
        ('Cuneo', 'CUN', 'Cuneo', 'Stadio Fratelli Paschiero', 3000, 'ITA-NW'),
        ('Sestri Levante', 'SES', 'Sestri Levante', 'Stadio Giuseppe Sivori', 2000, 'ITA-NW'),
        ('Atalanta U23', 'ATU', 'Bergamo', 'Stadio Comunale di Caravaggio', 2000, 'ITA-LOM'),
        ('Milan Futuro', 'MIF', 'Milano', 'Centro Sportivo Vismara', 2000, 'ITA-LOM'),
        ('Inter U23', 'INU', 'Milano', 'Stadio Breda', 2000, 'ITA-LOM'),
        ('Union Brescia', 'BRE', 'Brescia', 'Stadio Mario Rigamonti', 16000, 'ITA-LOM'),
        ('AlbinoLeffe', 'ALF', 'Leffe', 'Stadio AlbinoLeffe', 2000, 'ITA-LOM'),
        ('Pergolettese', 'PER', 'Crema', 'Stadio Giuseppe Voltini', 4099, 'ITA-LOM'),
        ('Pro Patria', 'PPA', 'Busto Arsizio', 'Stadio Carlo Speroni', 4500, 'ITA-LOM'),
        ('Renate', 'REN', 'Renate', 'Stadio Mino Favini', 1000, 'ITA-LOM'),
        ('Arzignano', 'ARZ', 'Arzignano', 'Stadio Dal Molin', 2000, 'ITA-NE'),
        ('Triestina', 'TRI', 'Trieste', 'Stadio Nereo Rocco', 32454, 'ITA-NE'),
        ('Virtus Verona', 'VVE', 'Verona', 'Stadio Gavagnin-Sinibaldo Nocini', 1500, 'ITA-NE'),
        ('Trento', 'TRN', 'Trento', 'Stadio Briamasco', 4000, 'ITA-NE'),
        ('Ravenna', 'RAV', 'Ravenna', 'Stadio Bruno Benelli', 12100, 'ITA-EMI'),
        ('Carpi', 'CPI', 'Carpi', 'Stadio Sandro Cabassi', 5500, 'ITA-EMI'),
    ],
    'Group B': [
        ('Pistoiese', 'PST', 'Pistoia', 'Stadio Marcello Melani', 13000, 'ITA-CEN'),
        ('Lucchese', 'LUC', 'Lucca', 'Stadio Porta Elisa', 12000, 'ITA-CEN'),
        ('Siena', 'SIE', 'Siena', 'Stadio Artemio Franchi', 15373, 'ITA-CEN'),
        ('Pianese', 'PIA', 'Piancastagnaio', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Grosseto', 'GRO', 'Grosseto', 'Stadio Carlo Zecchini', 10000, 'ITA-CEN'),
        ('Perugia', 'PGI', 'Perugia', 'Stadio Renato Curi', 28205, 'ITA-CEN'),
        ('Gubbio', 'GUB', 'Gubbio', 'Stadio Pietro Barbetti', 6000, 'ITA-CEN'),
        ('Vis Pesaro', 'VPE', 'Pesaro', 'Stadio Tonino Benelli', 4898, 'ITA-CEN'),
        ('Ancona', 'ANC', 'Ancona', 'Stadio Del Conero', 26000, 'ITA-CEN'),
        ('Recanatese', 'RCN', 'Recanati', 'Stadio Nicola Tubaldi', 2000, 'ITA-CEN'),
        ('Latina', 'LAT', 'Latina', 'Stadio Domenico Francioni', 9372, 'ITA-LAZ'),
        ('Ferentino', 'FER', 'Ferentino', 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Pescara', 'PES', 'Pescara', 'Stadio Adriatico', 20515, 'ITA-LAZ'),
        ('Teramo', 'TER', 'Teramo', 'Stadio Gaetano Bonolis', 7498, 'ITA-LAZ'),
        ("L'Aquila", 'LAQ', "L'Aquila", "Stadio Gran Sasso d'Italia", 1800, 'ITA-LAZ'),
        ('Campobasso', 'CAM', 'Campobasso', 'Stadio Nuovo Romagnoli', 25000, 'ITA-LAZ'),
        ('Monterosi', 'MON', 'Monterosi', 'Stadio Gaetano Scardelle', 1200, 'ITA-LAZ'),
        ('Viterbese', 'VIT', 'Viterbo', 'Stadio Enrico Rocchi', 5500, 'ITA-LAZ'),
        ('Isernia', 'ISE', 'Isernia', 'Stadio Mario Lancellotta', 5000, 'ITA-LAZ'),
        ('Vastogirardi', 'VAG', 'Vastogirardi', 'Stadio Comunale', 1000, 'ITA-LAZ'),
    ],
    'Group C': [
        ('Savoia', 'SAV', 'Torre Annunziata', 'Stadio Alfredo Giraud', 10000, 'ITA-SUD'),
        ('Casertana', 'CAS', 'Caserta', 'Stadio Alberto Pinto', 12000, 'ITA-SUD'),
        ('Cavese', 'CAV', "Cava de' Tirreni", 'Stadio Simonetta Lamberti', 7688, 'ITA-SUD'),
        ('Turris', 'TUR', 'Torre del Greco', 'Stadio Amerigo Liguori', 6000, 'ITA-SUD'),
        ('Sorrento', 'SOR', 'Sorrento', 'Stadio Italia', 3600, 'ITA-SUD'),
        ('Foggia', 'FOG', 'Foggia', 'Stadio Pino Zaccheria', 25100, 'ITA-SUD'),
        ('Audace Cerignola', 'CER', 'Cerignola', 'Stadio Domenico Monterisi', 7500, 'ITA-SUD'),
        ('Monopoli', 'MNP', 'Monopoli', 'Stadio Vito Simone Veneziani', 6800, 'ITA-SUD'),
        ('Potenza', 'POT', 'Potenza', 'Stadio Alfredo Viviani', 13000, 'ITA-CAL'),
        ('Cosenza', 'COS', 'Cosenza', 'Stadio San Vito-Gigi Marulla', 24860, 'ITA-CAL'),
        ('Crotone', 'CRO', 'Crotone', 'Stadio Ezio Scida', 16000, 'ITA-CAL'),
        ('Vibonese', 'VIB', 'Vibo Valentia', 'Stadio Luigi Razza', 6000, 'ITA-CAL'),
        ('Matera', 'MAT', 'Matera', 'Stadio XXI Settembre-Franco Salerno', 7000, 'ITA-CAL'),
        ('Catania', 'CTA', 'Catania', 'Stadio Angelo Massimino', 23973, 'ITA-ISL'),
        ('Messina', 'MES', 'Messina', 'Stadio Franco Scoglio', 34818, 'ITA-ISL'),
        ('Trapani', 'TRA', 'Trapani', 'Stadio Polisportivo Provinciale', 7000, 'ITA-ISL'),
        ('Siracusa', 'SIR', 'Siracusa', 'Stadio Nicola De Simone', 5000, 'ITA-ISL'),
        ('Licata', 'LIC', 'Licata', 'Stadio Dino Liotta', 6000, 'ITA-ISL'),
        ('Olbia', 'OLB', 'Olbia', 'Stadio Bruno Nespoli', 4000, 'ITA-ISL'),
        ('Torres', 'TOR', 'Sassari', 'Stadio Vanni Sanna', 12000, 'ITA-ISL'),
    ],
}

SERIE_D = {
    'Group A': [
        ('Chisola', 'CHI', 'Vinovo', 'Stadio Comunale', 1000, 'ITA-NW'),
        ('Vado', 'VAD', 'Vado Ligure', 'Stadio Ferruccio Chittolina', 2500, 'ITA-NW'),
        ('Bra', 'BRA', 'Bra', 'Stadio Attilio Bravi', 1000, 'ITA-NW'),
        ('Asti', 'AST', 'Asti', 'Stadio Censin Bosia', 6000, 'ITA-NW'),
        ('Casale', 'CSL', 'Casale Monferrato', 'Stadio Natale Palli', 5650, 'ITA-NW'),
        ('Chieri', 'CHR', 'Chieri', 'Stadio Piero De Paoli', 2000, 'ITA-NW'),
        ('Cirié', 'CIR', 'Cirié', 'Stadio Comunale', 1000, 'ITA-NW'),
        ('Derthona', 'DER', 'Tortona', 'Stadio Fausto Coppi', 2500, 'ITA-NW'),
        ('Gozzano', 'GOZ', 'Gozzano', "Stadio Alfredo d'Albertas", 1500, 'ITA-NW'),
        ('Lavagnese', 'LAV', 'Lavagna', 'Stadio Edoardo Riboli', 1500, 'ITA-NW'),
        ('Ligorna', 'LIG', 'Genova', 'Stadio Ligorna', 1000, 'ITA-NW'),
        ('Saluzzo', 'SAL', 'Saluzzo', 'Stadio Mauro Damiano', 2000, 'ITA-NW'),
        ('Sanremese', 'SNM', 'Sanremo', 'Stadio Comunale', 3000, 'ITA-NW'),
        ('Borgosesia', 'BOR', 'Borgosesia', 'Stadio Comunale', 1000, 'ITA-NW'),
        ('Cairese', 'CAI', 'Cairo Montenotte', 'Stadio Comunale', 1000, 'ITA-NW'),
        ('Albenga', 'ALL', 'Albenga', 'Stadio Annibale Riva', 2500, 'ITA-NW'),
        ('Imperia', 'IMP', 'Imperia', 'Stadio Nino Ciccione', 4000, 'ITA-NW'),
        ('RapalloBogliasco', 'RAP', 'Rapallo', 'Stadio Umberto Macera', 1000, 'ITA-NW'),
    ],
    'Group B': [
        ('Varese', 'VAR', 'Varese', 'Stadio Franco Ossola', 8500, 'ITA-LOM'),
        ('Seregno', 'SRG', 'Seregno', 'Stadio Ferruccio', 3600, 'ITA-LOM'),
        ('Caronnese', 'CRN', 'Caronno Pertusella', 'Stadio Comunale', 1000, 'ITA-LOM'),
        ('Folgore Caratese', 'FOC', 'Carate Brianza', 'Stadio XXV Aprile', 2000, 'ITA-LOM'),
        ('Pontisola', 'PON', 'Ponte San Pietro', 'Stadio Giacomo Matteotti', 1500, 'ITA-LOM'),
        ('Ciserano', 'CIS', 'Ciserano', 'Stadio Comunale', 1000, 'ITA-LOM'),
        ('NibionnOggiono', 'NIB', 'Nibionno', 'Stadio Comunale', 500, 'ITA-LOM'),
        ('Villa Valle', 'VIV', "Villa d'Almè", 'Stadio Comunale', 500, 'ITA-LOM'),
        ('Brusaporto', 'BRU', 'Brusaporto', 'Stadio Comunale', 500, 'ITA-LOM'),
        ('Real Calepina', 'RCL', 'Calepio', 'Stadio Comunale', 500, 'ITA-LOM'),
        ('Arconatese', 'ARC', 'Arconate', 'Stadio Comunale', 500, 'ITA-LOM'),
        ('Sangiuliano City', 'SGC', 'San Giuliano Milanese', 'Stadio Comunale', 1000, 'ITA-LOM'),
        ('Crema', 'CRM', 'Crema', 'Stadio Giuseppe Voltini', 4099, 'ITA-LOM'),
        ('Fanfulla', 'FAN', 'Lodi', 'Stadio Dossenina', 2200, 'ITA-LOM'),
        ('Oltrepò', 'OLT', 'Voghera', 'Stadio Comunale', 1500, 'ITA-LOM'),
        ('Pavia', 'PAV', 'Pavia', 'Stadio Pietro Fortunati', 6000, 'ITA-LOM'),
        ('Legnano', 'LEG', 'Legnano', 'Stadio Giovanni Mari', 2500, 'ITA-LOM'),
        ('Rhodense', 'RHO', 'Rho', 'Stadio Luigi Panetti', 1500, 'ITA-LOM'),
    ],
    'Group C': [
        ('Virtus Bolzano', 'VBO', 'Bolzano', 'Stadio Righi', 1000, 'ITA-NE'),
        ('Cjarlins Muzane', 'CJM', 'Carlino', 'Stadio Comunale', 1000, 'ITA-NE'),
        ('Dolomiti Bellunesi', 'DOB', 'Belluno', 'Stadio Polisportivo', 2500, 'ITA-NE'),
        ('Mestre', 'MTR', 'Mestre', 'Stadio Francesco Baracca', 2000, 'ITA-NE'),
        ('Este', 'EST', 'Este', 'Stadio Comunale', 1000, 'ITA-NE'),
        ('Adriese', 'ADR', 'Adria', 'Stadio Luigi Bellino', 3000, 'ITA-NE'),
        ('Luparense', 'LUP', 'San Martino di Lupari', 'Stadio Comunale', 1000, 'ITA-NE'),
        ('Montebelluna', 'MBL', 'Montebelluna', 'Stadio San Vigilio', 2000, 'ITA-NE'),
        ('Portogruaro', 'POR', 'Portogruaro', 'Stadio Pier Giovanni Mecchia', 4000, 'ITA-NE'),
        ('Chioggia', 'CHG', 'Chioggia', 'Stadio Aldo e Dino Ballarin', 3000, 'ITA-NE'),
        ('Treviso', 'TRE', 'Treviso', 'Stadio Omobono Tenni', 9500, 'ITA-NE'),
        ('Bassano', 'BAS', 'Bassano del Grappa', 'Stadio Rino Mercante', 3000, 'ITA-NE'),
        ('Legnago', 'LGA', 'Legnago', 'Stadio Mario Sandrini', 1500, 'ITA-NE'),
        ('Villafranca', 'VIL', 'Villafranca di Verona', 'Stadio Comunale', 1000, 'ITA-NE'),
        ('Sanvitese', 'SNV', 'San Vito al Tagliamento', 'Stadio Comunale', 1000, 'ITA-NE'),
        ('Sacilese', 'SAC', 'Sacile', 'Stadio XXV Aprile', 1000, 'ITA-NE'),
        ('Tamai', 'TAM', 'Brugnera', 'Stadio Comunale', 1000, 'ITA-NE'),
        ('Brian Lignano', 'BRL', 'Lignano Sabbiadoro', 'Stadio Comunale', 1000, 'ITA-NE'),
    ],
    'Group D': [
        ('Colorno', 'COL', 'Colorno', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Correggese', 'COR', 'Correggio', 'Stadio Walter Borelli', 1500, 'ITA-EMI'),
        ('Fiorenzuola', 'FIO', "Fiorenzuola d'Arda", 'Stadio Comunale', 4000, 'ITA-EMI'),
        ('Piacenza', 'PIA', 'Piacenza', 'Stadio Leonardo Garilli', 21608, 'ITA-EMI'),
        ('Borgo San Donnino', 'BSD', 'Fidenza', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Corticella', 'CTL', 'Bologna', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Mezzolara', 'MEZ', 'Budrio', 'Stadio Pietro Mongardi', 1000, 'ITA-EMI'),
        ('Sasso Marconi', 'SSM', 'Sasso Marconi', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Vigor Carpaneto', 'VCA', 'Carpaneto Piacentino', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Imolese', 'IMO', 'Imola', 'Stadio Romeo Galli', 4000, 'ITA-EMI'),
        ('Forlì', 'FOR', 'Forlì', 'Stadio Tullo Morgagni', 3000, 'ITA-EMI'),
        ('Savignanese', 'SVN', 'Savignano sul Rubicone', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Riccione', 'RIC', 'Riccione', 'Stadio Italo Nicoletti', 3000, 'ITA-EMI'),
        ('Cattolica', 'CTT', 'Cattolica', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Fiorano', 'FIR', 'Fiorano Modenese', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Formigine', 'FRM', 'Formigine', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Castelfranco', 'CFA', 'Castelfranco Emilia', 'Stadio Comunale', 1000, 'ITA-EMI'),
        ('Progresso', 'PRO', 'Bologna', 'Stadio Comunale', 1000, 'ITA-EMI'),
    ],
    'Group E': [
        ('Ternana', 'TNA', 'Terni', 'Stadio Libero Liberati', 22000, 'ITA-CEN'),
        ('Poggibonsi', 'POG', 'Poggibonsi', 'Stadio Stefano Lotti', 5000, 'ITA-CEN'),
        ('Sinalunghese', 'SIN', 'Sinalunga', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('San Donato Tavarnelle', 'SDT', 'Barberino Tavarnelle', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Figline', 'FIG', 'Figline Valdarno', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Montevarchi', 'MTV', 'Montevarchi', 'Stadio Gastone Brilli Peri', 5000, 'ITA-CEN'),
        ('Trestina', 'TRS', 'Città di Castello', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Follonica Gavorrano', 'FGR', 'Gavorrano', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Livorno', 'LIV', 'Livorno', 'Stadio Armando Picchi', 19238, 'ITA-CEN'),
        ('Ponsacco', 'PNS', 'Ponsacco', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Prato', 'PRA', 'Prato', 'Stadio Lungobisenzio', 6750, 'ITA-CEN'),
        ('Pietrasanta', 'PIE', 'Pietrasanta', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Altopascio', 'ALT', 'Altopascio', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Aglianese', 'AGL', 'Agliana', 'Stadio Bellucci', 2000, 'ITA-CEN'),
        ('Larcianese', 'LAR', 'Larciano', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Terranuova Traiana', 'TTR', 'Terranuova Bracciolini', 'Stadio Comunale', 1000, 'ITA-CEN'),
        ('Vigor Senigallia', 'VSN', 'Senigallia', 'Stadio Misa', 3000, 'ITA-CEN'),
        ('Jesina', 'JES', 'Jesi', 'Stadio Pacifico Carotti', 5000, 'ITA-CEN'),
    ],
    'Group F': [
        ('Trastevere', 'TVE', 'Roma', 'Stadio Vittorio Bachelet', 1000, 'ITA-LAZ'),
        ('Cynthialbalonga', 'CYI', 'Albano Laziale', 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Flaminia', 'FLM', 'Civita Castellana', 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Tivoli', 'TIV', 'Tivoli', 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Ostiamare', 'OST', 'Roma', 'Stadio Pescatori', 2000, 'ITA-LAZ'),
        ('Termoli', 'TRM', 'Termoli', 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Agnonese', 'AGN', 'Agnone', 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Notaresco', 'NOT', 'Notaresco', 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Avezzano', 'AVZ', 'Avezzano', 'Stadio Comunale', 2000, 'ITA-LAZ'),
        ('Chieti', 'CHE', 'Chieti', 'Stadio Guido Angelini', 12000, 'ITA-LAZ'),
        ('Vastese', 'VAS', 'Vasto', 'Stadio Valerio Bianchi', 5000, 'ITA-LAZ'),
        ('Giulianova', 'GIU', 'Giulianova', 'Stadio Rubens Fadini', 5000, 'ITA-LAZ'),
        ('Santegidiese', 'STG', "Sant'Egidio alla Vibrata", 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Sora', 'SRA', 'Sora', 'Stadio Claudio Tomei', 6000, 'ITA-LAZ'),
        ('Cassino', 'CSO', 'Cassino', 'Stadio Gino Salveti', 3000, 'ITA-LAZ'),
        ('Gaeta', 'GAE', 'Gaeta', 'Stadio Antonio Riciniello', 2000, 'ITA-LAZ'),
        ('Nettuno', 'NET', 'Nettuno', 'Stadio Comunale', 1000, 'ITA-LAZ'),
        ('Anzio', 'ANZ', 'Anzio', 'Stadio Comunale', 1000, 'ITA-LAZ'),
    ],
    'Group G': [
        ('Nocerina', 'NOC', 'Nocera Inferiore', 'Stadio San Francesco d\'Assisi', 4000, 'ITA-SUD'),
        ('Paganese', 'PAG', 'Pagani', 'Stadio Marcello Torre', 5000, 'ITA-SUD'),
        ('Scafatese', 'SCA', 'Scafati', 'Stadio Comunale', 1000, 'ITA-SUD'),
        ('Pompei', 'POM', 'Pompei', 'Stadio Comunale', 1000, 'ITA-SUD'),
        ('Ercolanese', 'ERC', 'Ercolano', 'Stadio Comunale', 1000, 'ITA-SUD'),
        ('Palmese', 'PLM', 'Palma Campania', 'Stadio Comunale', 1000, 'ITA-SUD'),
        ('Gladiator', 'GLA', 'Santa Maria Capua Vetere', 'Stadio Piccirillo', 2000, 'ITA-SUD'),
        ('Ischia', 'ISC', 'Ischia', 'Stadio Enzo Mazzella', 5000, 'ITA-SUD'),
        ('Nola', 'NOL', 'Nola', 'Stadio Comunale', 1000, 'ITA-SUD'),
        ('Gravina', 'GRA', 'Gravina in Puglia', 'Stadio Comunale', 1000, 'ITA-SUD'),
        ('Bitonto', 'BIT', 'Bitonto', 'Stadio Comunale', 1000, 'ITA-SUD'),
        ('Barletta', 'BAR', 'Barletta', 'Stadio Cosimo Puttilli', 4000, 'ITA-SUD'),
        ('Andria', 'AND', 'Andria', 'Stadio degli Ulivi', 10000, 'ITA-SUD'),
        ('Manfredonia', 'MFD', 'Manfredonia', 'Stadio Miramare', 5000, 'ITA-SUD'),
        ('Brindisi', 'BRS', 'Brindisi', 'Stadio Fanuzzi', 8000, 'ITA-SUD'),
        ('Nardò', 'NRD', 'Nardò', 'Stadio Giovanni Paolo II', 5000, 'ITA-SUD'),
        ('Gallipoli', 'GAL', 'Gallipoli', 'Stadio Bianco', 4000, 'ITA-SUD'),
        ('Martina', 'MAR', 'Martina Franca', 'Stadio Comunale', 1000, 'ITA-SUD'),
    ],
    'Group H': [
        ('Francavilla', 'FRA', 'Francavilla in Sinni', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Melfi', 'MEL', 'Melfi', 'Stadio Arturo Valerio', 1000, 'ITA-CAL'),
        ('Lavello', 'LVL', 'Lavello', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Rotonda', 'ROT', 'Rotonda', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Pisticci', 'PST', 'Pisticci', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Lauria', 'LAU', 'Lauria', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Corigliano', 'CRG', 'Corigliano-Rossano', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Rende', 'RND', 'Rende', 'Stadio Marco Lorenzon', 5000, 'ITA-CAL'),
        ('Castrovillari', 'CTV', 'Castrovillari', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Acri', 'ACR', 'Acri', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Paolana', 'PAO', 'Paola', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Soverato', 'SOV', 'Soverato', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Lamezia', 'LAM', 'Lamezia Terme', "Stadio Guido D'Ippolito", 5000, 'ITA-CAL'),
        ('Reggina', 'REG', 'Reggio Calabria', 'Stadio Oreste Granillo', 27763, 'ITA-CAL'),
        ('Locri', 'LOC', 'Locri', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Siderno', 'SID', 'Siderno', 'Stadio Comunale', 1000, 'ITA-CAL'),
        ('Gioiese', 'GIO', 'Gioia Tauro', 'Stadio Polivalente', 1000, 'ITA-CAL'),
        ('Taurianova', 'TAU', 'Taurianova', 'Stadio Comunale', 1000, 'ITA-CAL'),
    ],
    'Group I': [
        ('Akragas', 'AKR', 'Agrigento', 'Stadio Esseneto', 12000, 'ITA-ISL'),
        ('Marsala', 'MRS', 'Marsala', 'Stadio Antonino Lombardo Angotta', 10000, 'ITA-ISL'),
        ('Mazara', 'MZA', 'Mazara del Vallo', 'Stadio Nino Vaccara', 4000, 'ITA-ISL'),
        ('Ragusa', 'RAG', 'Ragusa', 'Stadio Aldo Campo', 4000, 'ITA-ISL'),
        ('Modica', 'MDC', 'Modica', 'Stadio Vincenzo Barone', 4000, 'ITA-ISL'),
        ('Paternò', 'PAT', 'Paternò', 'Stadio Comunale', 1000, 'ITA-ISL'),
        ('Enna', 'ENN', 'Enna', 'Stadio Generale Gaeta', 1000, 'ITA-ISL'),
        ('Gela', 'GEL', 'Gela', 'Stadio Vincenzo Presti', 4000, 'ITA-ISL'),
        ('Nissa', 'NSA', 'Caltanissetta', 'Stadio Marco Tomaselli', 12000, 'ITA-ISL'),
        ('Sancataldese', 'SCD', 'San Cataldo', 'Stadio Valentino Mazzola', 1000, 'ITA-ISL'),
        ('Leonfortese', 'LEO', 'Leonforte', 'Stadio Comunale', 1000, 'ITA-ISL'),
        ('Barcellona', 'BCL', 'Barcellona Pozzo di Gotto', 'Stadio Comunale', 1000, 'ITA-ISL'),
        ('Milazzo', 'MLZ', 'Milazzo', 'Stadio Comunale', 1000, 'ITA-ISL'),
        ('Patti', 'PTT', 'Patti', 'Stadio Comunale', 1000, 'ITA-ISL'),
        ("Sant'Agata", 'SAG', "Sant'Agata di Militello", 'Stadio Comunale', 1000, 'ITA-ISL'),
        ('Tortolì', 'TTL', 'Tortolì', 'Stadio Comunale', 1000, 'ITA-ISL'),
        ('Budoni', 'BUD', 'Budoni', 'Stadio Comunale', 1000, 'ITA-ISL'),
        ('Carbonia', 'CRB', 'Carbonia', 'Stadio Zoboli', 3000, 'ITA-ISL'),
    ],
}

## The four SD reserve stubs: inactive rows (stub = 1) that refill an SD place
## when a U23 side is expelled from the closed floor. They are excluded from
## every count, table and fixture list until activated.
SD_RESERVE_STUBS = [
    ('Riserve Nord Ovest', 'RNO', 'Torino', 'Stadio Comunale', 1000, 'ITA-NW'),
    ('Riserve Lombardia', 'RLO', 'Milano', 'Stadio Comunale', 1000, 'ITA-LOM'),
    ('Riserve Centro', 'RCE', 'Roma', 'Stadio Comunale', 1000, 'ITA-LAZ'),
    ('Riserve Sud', 'RSU', 'Napoli', 'Stadio Comunale', 1000, 'ITA-SUD'),
]

## U23 filial abbr -> senior abbr, pointing at the Serie A parent clubs.
RESERVE_OF = {
    'SC3': {
        'JNG': 'JUV',
        'ATU': 'ATA',
        'MIF': 'MIL',
        'INU': 'INT',
    },
}

ITALY_REGIONS = [
    'ITA-NW', 'ITA-LOM', 'ITA-NE', 'ITA-EMI', 'ITA-CEN',
    'ITA-LAZ', 'ITA-SUD', 'ITA-CAL', 'ITA-ISL',
]

U23_PARENTS = {
    'JNG': ('ITA-JUV1', 'Juventus Next Gen'),
    'ATU': ('ITA-ATA1', 'Atalanta U23'),
    'MIF': ('ITA-MIL1', 'Milan Futuro'),
    'INU': ('ITA-INT1', 'Inter U23'),
}

COPPA_SERIE_C = ['Catania', 'Potenza', 'Ravenna', 'Union Brescia']


def verify_problems(snapshot: dict) -> list[str]:
    """Seed-side mirror of the Italian lower tiers, U23 links and CI pool."""
    problems: list[str] = []
    clubs = {cid: [c for c in snapshot["clubs"] if str(c.get("competition_id", "")) == cid]
             for cid in ("SC3", "SD")}
    if not clubs["SC3"] and not clubs["SD"]:
        return problems
    specs = {
        "SC3": {"size": 60, "groups": 3, "group_size": 20, "fixtures": 1140,
                "appearances": 38, "label": "serie_c_twelve"},
        "SD": {"size": 162, "groups": 9, "group_size": 18, "fixtures": 2754,
               "appearances": 34, "label": ""},
    }
    for cid, spec in specs.items():
        active = [c for c in clubs[cid] if int(c.get("stub", 0)) == 0]
        if len(active) != spec["size"]:
            problems.append(f"{cid}: {len(active)} active clubs, expected {spec['size']}")
        zones: dict[str, int] = {}
        for club in active:
            zones[str(club.get("zone", ""))] = zones.get(str(club.get("zone", "")), 0) + 1
            region = str(club.get("region", ""))
            if region not in ITALY_REGIONS:
                problems.append(f"{cid}: {club['id']} carries region {region!r}")
            players = club.get("players", [])
            keepers = sum(1 for p in players if p.get("role") == "GK")
            if len(players) < 18 or keepers < 2:
                problems.append(f"{cid}: {club['id']} ships {len(players)} players, "
                                f"{keepers} keepers")
        letters = [chr(65 + i) for i in range(spec["groups"])]
        want_zones = {f"Group {ch}": spec["group_size"] for ch in letters}
        if zones != want_zones:
            problems.append(f"{cid}: zone counts {zones}, expected {want_zones}")
        ids = {str(c["id"]) for c in active}
        rows = [fx for fx in snapshot.get("fixtures", []) if fx.get("competition_id") == cid]
        if len(rows) != spec["fixtures"]:
            problems.append(f"{cid}: {len(rows)} fixtures, expected {spec['fixtures']}")
        played: dict[str, int] = {club_id: 0 for club_id in ids}
        homes: dict[str, int] = {club_id: 0 for club_id in ids}
        for fx in rows:
            for side in ("home", "away"):
                club_id = str(fx[side])
                if club_id in played:
                    played[club_id] += 1
                    if side == "home":
                        homes[club_id] += 1
        half = spec["appearances"] // 2
        problems.extend(f"{cid}: {club_id} plays {n}, not {spec['appearances']}"
                        for club_id, n in played.items() if n != spec["appearances"])
        problems.extend(f"{cid}: {club_id} hosts {n}, not {half}"
                        for club_id, n in homes.items() if n != half)
    rules = {str(c["id"]): c.get("rules", {}) for c in snapshot["competitions"]
             if str(c.get("id")) in ("SC3", "SD")}
    sc3 = rules.get("SC3", {})
    if int(sc3.get("clubs", 0)) != 20 or int(sc3.get("groups", 0)) != 3 \
            or int(sc3.get("matchdays", 0)) != 38:
        problems.append("SC3: rules are not 20 clubs in three groups over 38 matchdays")
    if int(sc3.get("promotion_places", 0)) != 1 \
            or int(sc3.get("promotion_playoff_places", 0)) != 4 \
            or int(sc3.get("relegation_places", 0)) != 1 \
            or int(sc3.get("playout_places", 0)) != 4 \
            or int(sc3.get("promotion_skip_gap", 0)) != 0 \
            or str(sc3.get("playoff_format", "")) != "serie_c_twelve":
        problems.append("SC3: rules lost the Serie C bands or serie_c_twelve format")
    sd = rules.get("SD", {})
    if int(sd.get("clubs", 0)) != 18 or int(sd.get("groups", 0)) != 9 \
            or int(sd.get("matchdays", 0)) != 34:
        problems.append("SD: rules are not 18 clubs in nine groups over 34 matchdays")
    if int(sd.get("promotion_places", 0)) != 1 \
            or int(sd.get("promotion_playoff_places", 0)) != 0 \
            or int(sd.get("relegation_places", 0)) != 0 \
            or int(sd.get("floor_places", 0)) != 2 \
            or str(sd.get("playoff_format", "")) != "":
        problems.append("SD: rules lost the closed floor or promotion shape")
    reserves = [c for c in clubs["SD"] if int(c.get("stub", 0)) == 1]
    if len(reserves) != 4:
        problems.append(f"SD: {len(reserves)} reserve stubs, expected 4")
    by_abbr = {str(c.get("abbr", "")): c for c in clubs["SC3"]
               if int(c.get("stub", 0)) == 0}
    for abbr, (parent_id, name) in U23_PARENTS.items():
        club = by_abbr.get(abbr)
        if club is None:
            problems.append(f"SC3: missing U23 club {name} ({abbr})")
            continue
        if str(club.get("name", "")) != name:
            problems.append(f"SC3: {abbr} is named {club.get('name', '')!r}, not {name!r}")
        if str(club.get("reserve_of", "")) != parent_id:
            problems.append(f"SC3: {name} reserve_of is {club.get('reserve_of', '')!r}, "
                            f"not {parent_id}")
    linked = [c for c in clubs["SC3"] if str(c.get("reserve_of", "")) != ""]
    if len(linked) != len(U23_PARENTS):
        problems.append(f"SC3: {len(linked)} filial clubs, expected {len(U23_PARENTS)}")
    by_id = {str(c["id"]): c for c in snapshot["clubs"]}
    stubs = [c for c in snapshot["clubs"]
             if str(c.get("competition_id", "")) == "CI" and int(c.get("stub", 0)) == 1]
    if stubs:
        problems.append(f"CI: {len(stubs)} Serie C stubs remain")
    members = [row for row in snapshot.get("members", [])
               if str(row.get("competition_id", "")) == "CI"]
    roles: dict[str, int] = {}
    pr_names: set[str] = set()
    for row in members:
        role = str(row.get("role", ""))
        roles[role] = roles.get(role, 0) + 1
        if role == "PR":
            club = by_id.get(str(row.get("member_id", "")))
            if club is not None:
                pr_names.add(str(club.get("name", "")))
                if str(club.get("reserve_of", "")) != "":
                    problems.append(f"CI: reserve side {club.get('name', '')} entered PR")
                if str(club.get("competition_id", "")) == "SC3" \
                        and str(club.get("name", "")) not in COPPA_SERIE_C:
                    problems.append(f"CI: unexpected Serie C qualifier {club.get('name', '')}")
    if len(members) != 44 or len({str(r.get("member_id", "")) for r in members}) != 44:
        problems.append(f"CI: {len(members)} entrants, expected 44 distinct")
    if roles != {"PR": 8, "R1": 28, "R16": 8}:
        problems.append(f"CI: entry roles {roles}, expected PR 8 / R1 28 / R16 8")
    if not set(COPPA_SERIE_C).issubset(pr_names):
        problems.append(f"CI: preliminary round is missing a seeded Serie C club ({pr_names})")
    return problems
