import 'social_types.dart' show VisitGift;

const _names = {
  VisitGift.tea: [
    ('Roasted brown rice tea', 'toasted brown rice tea'),
    ('A pot of orange peel black tea', 'black tea with orange peel'),
    ('Green tea with two mint leaves', 'green tea with two mint leaves'),
    ('Barley tea in a clay pot', 'a clay pot of barley tea'),
    ('A cup of hot ginger tea', 'a cup of sliced ginger tea'),
    ('Half a bottle of warm buckwheat tea', 'half a flask of warm buckwheat tea'),
    ('Roasted tea in a tin', 'roasted tea in a little tin'),
    ('A little apple peel tea', 'apple peel flower tea'),
  ],
  VisitGift.pebble: [
    ('A gray pebble with a white line', 'a gray pebble with a white stripe'),
    ('A flat stone for skipping', 'a flat skipping stone'),
    ('A bluish pebble under the eaves', 'a blue-gray stone from under the eaves'),
    ('Crescent-shaped river stone', 'a crescent river pebble'),
    ('A pair of small pebbles with black spots', 'a pair of black-flecked pebbles'),
    ('A small round stone just picked from a rain gutter', 'a round stone from the rain gutter'),
    ('A small brown stone like a button', 'a brown button-shaped pebble'),
    ('A light red stream stone', 'a pale red creek pebble'),
  ],
  VisitGift.bookmark: [
    ('A pressed willow leaf bookmark', 'a pressed willow leaf bookmark'),
    ('Blue cloth bookmark', 'a bookmark cut from blue cloth'),
    ('A bookmark with an old ferry ticket corner', 'a bookmark made from a ferry ticket'),
    ('A cotton-thread bookmark with two knots', 'a cotton bookmark with two knots'),
    ('Thin bamboo bookmark', 'a thin bamboo bookmark'),
    ('Paper fish bookmark with ink dots', 'an ink-spotted paper fish bookmark'),
    ('A folded-corner floral paper bookmark', 'a folded piece of flowered paper'),
    ('Book strap with a small brass button sewn on', 'a book ribbon with a brass button'),
  ],
  VisitGift.shell: [
    ('White shell glowing with rice-grain light', 'a white shell with a pinprick of light'),
    ('Small conch cradling a faint glow', 'a little whelk with a glow inside'),
    ('A scallop shell with a fine bright line', 'a scallop with one bright ridge'),
    ('A milky-blue little night shell', 'a milky blue night shell'),
    ('A translucent crescent shell', 'a translucent crescent shell'),
    ('A pink clam shell with a bright rim', 'a pink clam shell with a luminous rim'),
    ('A yellow seashell like a window light', 'a yellow shell lit like a window'),
    ('A spiral shell hiding a bit of green light', 'a spiral shell with a glimmer of green'),
  ],
  // An empty-handed visitor can still carry home something from the host.
  VisitGift.none: [
    ('Half a piece of blue chalk', 'half a stick of blue chalk'),
    ('A small bunch of dried thyme', 'a sprig of dried thyme'),
    ('A rolled loop of cotton thread', 'a little coil of cotton thread'),
    ('A flower bean seed', 'a speckled bean seed'),
    ('A ceramic button', 'a clay button'),
    ('Small wooden spool of thread', 'a wooden thread spool'),
    ('A flattened little maple leaf', 'a small pressed maple leaf'),
    ('Half a piece of checked candy wrapper', 'a square of checked candy paper'),
  ],
};

/// Two suggestions for the writer; the final name comes from the visit itself.
List<String> visitGiftIdeas(VisitGift gift, {required bool english}) {
  final names = [..._names[gift]!]..shuffle();
  return [for (final (zh, en) in names.take(2)) english ? en : zh];
}
