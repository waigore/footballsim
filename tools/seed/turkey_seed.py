"""Turkish Super Lig and 1. Lig identities for the seed.

ESPN publishes `tur.1` but no usable `tur.2` feed for this window, so both tiers
ship from a curated 2026/27 snapshot (the owner-approved fallback on #1878): a
row is (display name, abbr, city, stadium, capacity). The 18 Super Lig clubs
are the 2026/27 field; the 20 1. Lig clubs are the lower tier's own field. There
are no reserve sides in the playable pyramid (the U21 Lig is abolished). Squads
are synthesised by `tools/seed/pl_snapshot.py`, never licensed, exactly as the
Belgian, Portuguese and Spanish lower tiers.
"""

TSL = [
    ('Galatasaray', 'GAL', 'Istanbul', 'Rams Park', 52223),
    ('Fenerbahçe', 'FEN', 'Istanbul', 'Şükrü Saracoğlu Stadium', 47834),
    ('Beşiktaş', 'BJK', 'Istanbul', 'Tüpraş Stadium', 42445),
    ('Trabzonspor', 'TRA', 'Trabzon', 'Şenol Güneş Sports Complex', 40782),
    ('İstanbul Başakşehir', 'SBA', 'Istanbul', 'Başakşehir Fatih Terim Stadium', 17319),
    ('Samsunspor', 'SAM', 'Samsun', 'Samsun Stadium', 33919),
    ('Konyaspor', 'KNY', 'Konya', 'Konya Metropolitan Municipality Stadium', 42000),
    ('Alanyaspor', 'ALA', 'Alanya', 'Alanya Stadium', 10842),
    ('Göztepe', 'GOZ', 'Izmir', 'Gürsel Aksel Stadium', 20040),
    ('Kasımpaşa', 'KAS', 'Istanbul', 'Recep Tayyip Erdoğan Stadium', 14234),
    ('Kocaelispor', 'KOC', 'Kocaeli', 'Kocaeli Stadium', 33413),
    ('Çaykur Rizespor', 'RIZ', 'Rize', 'Çaykur Rize Stadium', 15200),
    ('Gaziantep FK', 'GAZ', 'Gaziantep', 'Gaziantep Stadium', 33502),
    ('Erzurum BB', 'ERZ', 'Erzurum', 'Kazım Karabekir Stadium', 21000),
    ('Eyüpspor', 'EYU', 'Istanbul', 'Eyüp Stadium', 8000),
    ('Gençlerbirliği', 'GEN', 'Ankara', 'Eryaman Stadium', 20560),
    ('Çorum FK', 'COR', 'Çorum', 'Çorum City Stadium', 5000),
    ('Amed SFK', 'AME', 'Diyarbakır', 'Diyarbakır Stadium', 33000),
]

TL1 = [
    ('Kayserispor', 'KAY', 'Kayseri', 'RHG Enertürk Enerji Stadium', 32864),
    ('Sivasspor', 'SIV', 'Sivas', 'Sivas 4 Eylül Stadium', 27532),
    ('Bodrum FK', 'BOD', 'Bodrum', 'Bodrum İlçe Stadium', 4000),
    ('MKE Ankaragücü', 'ANK', 'Ankara', 'Eryaman Stadium', 20560),
    ('Fatih Karagümrük', 'KGM', 'Istanbul', 'Atatürk Olympic Stadium', 74753),
    ('Pendikspor', 'PEN', 'Istanbul', 'Pendik Stadium', 2500),
    ('Adana Demirspor', 'ADM', 'Adana', 'New Adana Stadium', 33543),
    ('Sakaryaspor', 'SAK', 'Sakarya', 'Sakarya Atatürk Stadium', 28000),
    ('Boluspor', 'BOL', 'Bolu', 'Bolu Atatürk Stadium', 8456),
    ('Bandırmaspor', 'BAN', 'Bandırma', 'Bandırma 17 Eylül Stadium', 12000),
    ('Manisa FK', 'MAN', 'Manisa', 'Manisa 19 Mayıs Stadium', 16500),
    ('Ümraniyespor', 'UMR', 'Istanbul', 'Ümraniye Stadium', 10000),
    ('İstanbulspor', 'IST', 'Istanbul', 'Yıldız Entegre Stadium', 5000),
    ('Keçiörengücü', 'KEC', 'Ankara', 'Aktepe Stadium', 4000),
    ('Erokspor', 'ERO', 'Istanbul', 'Esenyurt Necmi Kadıoğlu Stadium', 4000),
    ('Iğdır FK', 'IGD', 'Iğdır', 'Iğdır City Stadium', 4000),
    ('Serik Belediyespor', 'SRK', 'Antalya', 'Serik İsmail Oğan Stadium', 3000),
    ('Altay', 'ALT', 'Izmir', 'Alsancak Mustafa Denizli Stadium', 15000),
    ('Şanlıurfaspor', 'URF', 'Şanlıurfa', 'Şanlıurfa GAP Arena', 28965),
    ('Yeni Malatyaspor', 'MAL', 'Malatya', 'Malatya İnönü Stadium', 13000),
]

## The 16 lower-tier clubs that fill the Turkiye Kupasi's opening round. The
## seed ships no TFF 2. Lig or 3. Lig, so each is an identity and a rating band
## only. Tiers: 3 (2. Lig) through 5 (regional), split north and south.
TURKISH_STUBS = [
    ('Bursaspor', 'BUR', 'Bursa', 3, 'south', 62),
    ('Denizlispor', 'DEN', 'Denizli', 3, 'south', 61),
    ('Karşıyaka', 'KAR', 'Izmir', 3, 'south', 60),
    ('Sarıyer', 'SAR', 'Istanbul', 3, 'north', 60),
    ('Beykozspor', 'BEY', 'Istanbul', 3, 'north', 59),
    ('Darıca Gençlerbirliği', 'DAR', 'Darıca', 3, 'north', 59),
    ('Kırklarelispor', 'KIR', 'Kırklareli', 4, 'north', 58),
    ('Düzcespor', 'DUZ', 'Düzce', 4, 'north', 58),
    ('Etimesgut Belediyespor', 'ETI', 'Ankara', 4, 'south', 57),
    ('Somaspor', 'SOM', 'Manisa', 4, 'south', 57),
    ('Tarsus İdman Yurdu', 'TAR', 'Tarsus', 4, 'south', 56),
    ('Tepecikspor', 'TEP', 'Izmir', 5, 'south', 55),
    ('Arnavutköy Belediyespor', 'ARN', 'Istanbul', 5, 'north', 55),
    ('Küçükçekmece Sinopspor', 'KCS', 'Istanbul', 5, 'north', 54),
    ('İzmirspor', 'IZM', 'Izmir', 5, 'south', 54),
    ('Vefa', 'VEF', 'Istanbul', 6, 'north', 52),
]
