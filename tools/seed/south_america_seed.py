"""Colombian, Uruguayan, Ecuadorian and Chilean pyramids for the seed (#2254).

Each nation ships two tiers on the South American calendar year. The first tier
prefers ESPN (`col.1`, `uru.1`, `ecu.1`, `chi.1`: squads, and the table and
fixtures when the whole field resolves) and falls back to these curated rows;
ESPN publishes no usable second tier, so those always ship curated. A row is
(display name, abbr, city, stadium, capacity). First-tier names match the
frozen CONMEBOL club ranking in `conmebol_seed_data.CLUB_RANKING`, so the
season-one Libertadores and Sudamericana entrants resolve to real clubs and no
continental stub is minted for these four associations. Squads outside ESPN are
synthesised by `tools/seed/pl_snapshot.py`, never licensed. No tier carries a
reserve B-team.

Names are unique across the whole seed (River Plate Montevideo, Liverpool
Montevideo and Racing Montevideo keep the city so they never collide with the
Argentine or English clubs).
"""

CPA = [
    ('Atlético Nacional', 'NAL', 'Medellín', 'Estadio Atanasio Girardot', 40943),
    ('Millonarios', 'MIL', 'Bogotá', 'Estadio El Campín', 36343),
    ('Junior', 'JUN', 'Barranquilla', 'Estadio Metropolitano Roberto Meléndez', 46692),
    ('Deportivo Cali', 'DCI', 'Palmira', 'Estadio Deportivo Cali', 44000),
    ('América de Cali', 'AME', 'Cali', 'Estadio Olímpico Pascual Guerrero', 38588),
    ('Independiente Medellín', 'DIM', 'Medellín', 'Estadio Atanasio Girardot', 40943),
    ('Santa Fe', 'SFE', 'Bogotá', 'Estadio El Campín', 36343),
    ('Once Caldas', 'CAL', 'Manizales', 'Estadio Palogrande', 31611),
    ('Deportivo Pereira', 'PER', 'Pereira', 'Estadio Hernán Ramírez Villegas', 30297),
    ('Atlético Bucaramanga', 'BUC', 'Bucaramanga', 'Estadio Américo Montanini', 25000),
    ('Deportes Tolima', 'TOL', 'Ibagué', 'Estadio Manuel Murillo Toro', 28100),
    ('Águilas Doradas', 'AGD', 'Rionegro', 'Estadio Alberto Grisales', 14000),
    ('Alianza FC', 'AFC', 'Valledupar', 'Estadio Armando Maestre Pavajeau', 11000),
    ('Boyacá Chicó', 'BCH', 'Tunja', 'Estadio La Independencia', 20630),
    ('Cúcuta Deportivo', 'CUC', 'Cúcuta', 'Estadio General Santander', 42901),
    ('Deportivo Pasto', 'PAS', 'Pasto', 'Estadio Departamental Libertad', 20665),
    ('Fortaleza CEIF', 'FOR', 'Bogotá', 'Estadio Metropolitano de Techo', 8000),
    ('Internacional de Bogotá', 'IBO', 'Bogotá', 'Estadio Metropolitano de Techo', 8000),
    ('Jaguares de Córdoba', 'JAG', 'Montería', 'Estadio Jaraguay', 12000),
    ('Llaneros FC', 'LLA', 'Villavicencio', 'Estadio Bello Horizonte', 15000),
]

CPB = [
    ('Envigado', 'ENV', 'Envigado', 'Estadio Polideportivo Sur', 11000),
    ('Real Cartagena', 'RCA', 'Cartagena', 'Estadio Jaime Morón León', 16068),
    ('Atlético Huila', 'HUI', 'Neiva', 'Estadio Guillermo Plazas Alcid', 22000),
    ('Unión Magdalena', 'UMA', 'Santa Marta', 'Estadio Sierra Nevada', 16000),
    ('Patriotas Boyacá', 'PAT', 'Tunja', 'Estadio La Independencia', 20630),
    ('Deportes Quindío', 'QUI', 'Armenia', 'Estadio Centenario de Armenia', 20716),
    ('Orsomarso', 'ORS', 'Palmira', 'Estadio Francisco Rivera Escobar', 15300),
    ('Real Santander', 'RSA', 'Floridablanca', 'Estadio Álvaro Gómez Hurtado', 4500),
    ('Itagüí Leones', 'ITL', 'Itagüí', 'Estadio Metropolitano Ciudad de Itagüí', 12000),
    ('Bogotá FC', 'BFC', 'Bogotá', 'Estadio Metropolitano de Techo', 8000),
    ('Tigres FC', 'TIG', 'Soacha', 'Estadio Luis Carlos Galán Sarmiento', 5000),
    ('Barranquilla FC', 'BAQ', 'Barranquilla', 'Estadio Romelio Martínez', 8600),
    ('Atlético FC', 'ATF', 'Cali', 'Estadio Olímpico Pascual Guerrero', 38588),
    ('Internacional de Palmira', 'INP', 'Palmira', 'Estadio Francisco Rivera Escobar', 15300),
    ('Real Cundinamarca', 'RCU', 'Soacha', 'Estadio Luis Carlos Galán Sarmiento', 5000),
    ('Cortuluá', 'CTL', 'Tuluá', 'Estadio Doce de Octubre', 16000),
]

URU1 = [
    ('Peñarol', 'PEN', 'Montevideo', 'Estadio Campeón del Siglo', 40005),
    ('Nacional', 'NAC', 'Montevideo', 'Gran Parque Central', 34000),
    ('Defensor Sporting', 'DSC', 'Montevideo', 'Estadio Luis Franzini', 18000),
    ('Danubio', 'DAN', 'Montevideo', 'Estadio Jardines del Hipódromo', 18000),
    ('Liverpool Montevideo', 'LIV', 'Montevideo', 'Estadio Belvedere', 10000),
    ('Montevideo City Torque', 'MCT', 'Montevideo', 'Estadio Centenario', 60235),
    ('Boston River', 'BOS', 'Montevideo', 'Estadio Parque Capurro', 5500),
    ('Cerro Largo', 'CEL', 'Melo', 'Estadio Arquitecto Antonio Eleuterio Ubilla', 9000),
    ('Racing Montevideo', 'RAC', 'Montevideo', 'Parque Osvaldo Roberto', 8500),
    ('Montevideo Wanderers', 'WAN', 'Montevideo', 'Parque Alfredo Víctor Viera', 11000),
    ('Cerro', 'CER', 'Montevideo', 'Estadio Luis Tróccoli', 25000),
    ('Progreso', 'PSO', 'Montevideo', 'Parque Abraham Paladino', 8000),
    ('Juventud', 'JUV', 'Las Piedras', 'Parque Artigas', 6500),
    ('Deportivo Maldonado', 'MAL', 'Maldonado', 'Estadio Domingo Burgueño Miguel', 22000),
    ('Albion FC', 'ALB', 'Montevideo', 'Parque Dr. Carlos Suero', 4000),
    ('Central Español', 'CES', 'Montevideo', 'Parque Palermo', 6500),
]

URU2 = [
    ('Plaza Colonia', 'PCO', 'Colonia del Sacramento', 'Parque Juan Prandi', 4500),
    ('Miramar Misiones', 'MIR', 'Montevideo', 'Parque Luis Méndez Piana', 6500),
    ('Rampla Juniors', 'RAM', 'Montevideo', 'Estadio Olímpico', 6000),
    ('River Plate Montevideo', 'RIV', 'Montevideo', 'Parque Federico Omar Saroldi', 6000),
    ('Centro Atlético Fénix', 'FEN', 'Montevideo', 'Parque Capurro', 5500),
    ('Rentistas', 'REN', 'Montevideo', 'Complejo Rentistas', 10600),
    ('Uruguay Montevideo', 'UMO', 'Montevideo', 'Complejo Uruguay Montevideo', 2000),
    ('Atenas de San Carlos', 'ATE', 'San Carlos', 'Estadio Atenas', 6000),
    ('Villa Española', 'VES', 'Montevideo', 'Estadio Obdulio Varela', 6000),
    ('Colón FC', 'CFC', 'Montevideo', 'Parque Pedro Arispe', 3000),
    ('Oriental de La Paz', 'ORI', 'La Paz', 'Parque Oriental', 3000),
    ('Sud América', 'IAS', 'Montevideo', 'Parque Carlos Ángel Fossa', 6000),
    ('Tacuarembó', 'TAC', 'Tacuarembó', 'Estadio Raúl Goyenola', 12000),
    ('Canadian SC', 'CAN', 'Montevideo', 'Parque Huracán', 2000),
]

ECU1 = [
    ('Independiente del Valle', 'IDV', 'Sangolquí', 'Estadio Banco Guayaquil', 12000),
    ('LDU Quito', 'LDU', 'Quito', 'Estadio Rodrigo Paz Delgado', 41575),
    ('Barcelona SC', 'BAR', 'Guayaquil', 'Estadio Monumental Isidro Romero Carbo', 57267),
    ('Emelec', 'EME', 'Guayaquil', 'Estadio George Capwell', 40020),
    ('Universidad Católica del Ecuador', 'UCA', 'Quito', 'Estadio Olímpico Atahualpa', 35742),
    ('Aucas', 'AUC', 'Quito', 'Estadio Gonzalo Pozo Ripalda', 18799),
    ('Orense', 'ORE', 'Machala', 'Estadio 9 de Mayo', 16456),
    ('Delfín', 'DEL', 'Manta', 'Estadio Jocay', 17834),
    ('Macará', 'MAC', 'Ambato', 'Estadio Bellavista', 16467),
    ('Deportivo Cuenca', 'CUE', 'Cuenca', 'Estadio Alejandro Serrano Aguilar', 16540),
    ('Técnico Universitario', 'TUA', 'Ambato', 'Estadio Bellavista', 16467),
    ('Mushuc Runa', 'MUS', 'Ambato', 'Estadio COAC Mushuc Runa', 8200),
    ('Guayaquil City', 'GCF', 'Guayaquil', 'Estadio Christian Benítez', 10152),
    ('Libertad FC', 'LFC', 'Loja', 'Estadio Federativo Reina del Cisne', 14935),
    ('Manta FC', 'MAN', 'Manta', 'Estadio Jocay', 17834),
    ('Leones del Norte', 'LEO', 'Ibarra', 'Estadio Olímpico de Ibarra', 17260),
]

ECU2 = [
    ('El Nacional', 'ENA', 'Quito', 'Estadio Olímpico Atahualpa', 35742),
    ('Imbabura', 'IMB', 'Ibarra', 'Estadio Olímpico de Ibarra', 17260),
    ('Cumbayá', 'CUM', 'Quito', 'Estadio Olímpico Atahualpa', 35742),
    ('Gualaceo', 'GUA', 'Gualaceo', 'Estadio Jorge Andrade Cantos', 8000),
    ('Vargas Torres', 'VTO', 'Esmeraldas', 'Estadio Folke Anderson', 14000),
    ('9 de Octubre', 'NOC', 'Guayaquil', 'Estadio Modelo Alberto Spencer', 42000),
    ('Chacaritas', 'CHA', 'Pelileo', 'Estadio Ciudad de Pelileo', 3000),
    ('América de Quito', 'AMQ', 'Quito', 'Estadio Olímpico Atahualpa', 35742),
    ('San Antonio', 'SAN', 'Ibarra', 'Estadio Olímpico de Ibarra', 17260),
    ('Búhos ULVR', 'BUH', 'Guayaquil', 'Estadio Modelo Alberto Spencer', 42000),
]

CHI1 = [
    ('Colo-Colo', 'COL', 'Santiago', 'Estadio Monumental David Arellano', 43000),
    ('Universidad Católica', 'UCC', 'Santiago', 'Claro Arena', 20000),
    ('Universidad de Chile', 'UCH', 'Santiago', 'Estadio Nacional', 48665),
    ('Palestino', 'PAL', 'Santiago', 'Estadio Municipal de La Cisterna', 12000),
    ('Cobresal', 'COB', 'El Salvador', 'Estadio El Cobre', 12000),
    ('Huachipato', 'HUA', 'Talcahuano', 'Estadio Huachipato-CAP Acero', 10500),
    ('Ñublense', 'NUB', 'Chillán', 'Estadio Nelson Oyarzún', 12000),
    ('Audax Italiano', 'AUD', 'Santiago', 'Estadio Bicentenario de La Florida', 12000),
    ('Everton de Viña', 'EVE', 'Viña del Mar', 'Estadio Sausalito', 22360),
    ("O'Higgins", 'OHI', 'Rancagua', 'Estadio El Teniente', 13849),
    ('Coquimbo Unido', 'COQ', 'Coquimbo', 'Estadio Francisco Sánchez Rumoroso', 18750),
    ('Unión La Calera', 'ULC', 'La Calera', 'Estadio Nicolás Chahuán', 9200),
    ('Deportes La Serena', 'LSE', 'La Serena', 'Estadio La Portada', 18243),
    ('Deportes Limache', 'LIM', 'Limache', 'Estadio Lucio Fariña', 3000),
    ('Deportes Concepción', 'DCO', 'Concepción', 'Estadio Ester Roa', 30448),
    ('Universidad de Concepción', 'UDC', 'Concepción', 'Estadio Ester Roa', 30448),
]

CHI2 = [
    ('Cobreloa', 'CBL', 'Calama', 'Estadio Zorros del Desierto', 12346),
    ('Unión Española', 'UES', 'Santiago', 'Estadio Santa Laura', 19000),
    ('Deportes Iquique', 'IQU', 'Iquique', 'Estadio Tierra de Campeones', 13171),
    ('Santiago Wanderers', 'SWA', 'Valparaíso', 'Estadio Elías Figueroa Brander', 20575),
    ('Deportes Copiapó', 'CPP', 'Copiapó', 'Estadio Luis Valenzuela Hermosilla', 8000),
    ('Deportes Temuco', 'TEM', 'Temuco', 'Estadio Germán Becker', 18413),
    ('Magallanes', 'MAG', 'San Bernardo', 'Estadio Municipal de San Bernardo', 3500),
    ('San Luis de Quillota', 'SLQ', 'Quillota', 'Estadio Lucio Fariña', 7680),
    ('Rangers de Talca', 'RAN', 'Talca', 'Estadio Fiscal de Talca', 16070),
    ('Deportes Antofagasta', 'ANT', 'Antofagasta', 'Estadio Calvo y Bascuñán', 21178),
    ('Curicó Unido', 'CUR', 'Curicó', 'Estadio La Granja', 8278),
    ('Deportes Recoleta', 'REC', 'Recoleta', 'Estadio Municipal de La Pintana', 6000),
    ('Santiago Morning', 'SMO', 'Santiago', 'Estadio Municipal de La Pintana', 6000),
    ('San Marcos de Arica', 'SMA', 'Arica', 'Estadio Carlos Dittborn', 9746),
    ('Unión San Felipe', 'USF', 'San Felipe', 'Estadio Municipal de San Felipe', 12000),
    ('Deportes Santa Cruz', 'DSC', 'Santa Cruz', 'Estadio Joaquín Muñoz García', 5000),
]

## ESPN display names -> the seed's club names, per nation.
ESPN_ALIASES = {
    'Colombia': {
        'Atlético Junior': 'Junior',
        'Independiente Santa Fe': 'Santa Fe',
        'Boyacá Chicó FC': 'Boyacá Chicó',
    },
    'Uruguay': {
        'Liverpool': 'Liverpool Montevideo',
        'Racing (Montevideo)': 'Racing Montevideo',
        'Central Español Fútbol Club': 'Central Español',
    },
    'Ecuador': {
        'Liga de Quito': 'LDU Quito',
        'Universidad Católica (Quito)': 'Universidad Católica del Ecuador',
        'Libertad (Ecuador)': 'Libertad FC',
        'Manta F.C.': 'Manta FC',
        'Guayaquil City FC': 'Guayaquil City',
        'Leones': 'Leones del Norte',
    },
    'Chile': {
        'Colo Colo': 'Colo-Colo',
        'Everton CD': 'Everton de Viña',
        'La Serena': 'Deportes La Serena',
        'Deportes Concepcion': 'Deportes Concepción',
    },
}

## Per competition: (country, curated rows). The first tier of each pair is the
## one that tries ESPN first.
TIERS = {
    'CPA': ('Colombia', CPA), 'CPB': ('Colombia', CPB),
    'URU1': ('Uruguay', URU1), 'URU2': ('Uruguay', URU2),
    'ECU1': ('Ecuador', ECU1), 'ECU2': ('Ecuador', ECU2),
    'CHI1': ('Chile', CHI1), 'CHI2': ('Chile', CHI2),
}
FIRST_TIERS = ('CPA', 'URU1', 'ECU1', 'CHI1')

## Copa AUF Uruguay's two interior (OFI) amateur clubs and Copa Ecuador's six
## Segunda Categoría clubs, distinct from the league clubs. (name, abbr, city,
## band).
URU_CUP_STUBS = [
    ('Deportivo Colonia', 'DCO', 'Colonia del Sacramento', 52),
    ('Paysandú FC', 'PFC', 'Paysandú', 51),
]

ECU_CUP_STUBS = [
    ('LDU Portoviejo', 'LDP', 'Portoviejo', 53),
    ('Atlético Santo Domingo', 'ASD', 'Santo Domingo', 52),
    ('Deportivo Quevedo', 'DQU', 'Quevedo', 52),
    ('Fuerza Amarilla', 'FAM', 'Machala', 52),
    ('Olmedo', 'OLM', 'Riobamba', 53),
    ('Deportivo Azogues', 'DAZ', 'Azogues', 51),
]
