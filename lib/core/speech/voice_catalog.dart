import 'dart:io';

import 'voice_pack.dart';

const _supertonic =
    'https://huggingface.co/csukuangfj2/sherpa-onnx-supertonic-3-tts-int8-2026-05-11/resolve/'
    'cca5a0e6c96e1d2c720986bf7e75fcc81dee3ae4';
const _sileroData =
    'https://raw.githubusercontent.com/some1-in-here/silero-tts-onnx/'
    '5449bae2b4afe742185ad39f9d817c3565f6232d/silero_onnx/data';

/// The rules of the Russian language for every voice of RHVoice.
const _rhvoiceRussian = VoiceFile(
  'https://rhvoice.org/download/RHVoice-language-Russian-v2.10.zip',
  1582702,
  'f97f55d179540c0cf7216e05635349d763622d6bdbae5a96c8aed83477cb9d59',
  unpackTo: 'lang',
);

/// The code of Silero may not be distributed together with espeak-ng, see README.md,
/// «License». A build for oneself has it with `--dart-define=SILERO=true`.
const sileroIncluded = bool.fromEnvironment('SILERO');

/// Where the voices come from and their licences: README.md, «Voices».
///
/// The best come first. Silero is on top, as it alone puts the stress by the meaning. RHVoice is
/// last: it is clean but sounds like a machine, which the measurements do not notice. Inside an
/// engine the voices follow the cleanness of the sound (DNSMOS) and the letters that speech
/// recognition mistook (GigaAM v3) on twelve sentences; «Женский 3» is first by ear.
final voiceCatalog = [
  // shortcut: the ONNX Runtime of sherpa_onnx for macOS is hidden inside its library;
  // add a separate one when Silero is wanted there.
  if (sileroIncluded && Platform.isAndroid) _silero,
  _supertonic3,
  const VoicePack(
    id: 'piper-irina',
    engine: VoiceEngine.piper,
    speakers: {0: 'Ирина'},
    files: [
      VoiceFile(
        'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-ru_RU-irina-medium-int8.tar.bz2',
        21149417,
        'b0000a509f7551a80742eed5c43b8eb03f469cb9f0a42f6feee96ce0da0ebab8',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'piper-denis',
    engine: VoiceEngine.piper,
    speakers: {0: 'Денис'},
    files: [
      VoiceFile(
        'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-ru_RU-denis-medium-int8.tar.bz2',
        21058905,
        'd710e29eb7854c42461d16d65d3cef753cc559639ca75806edc75ba71f23af66',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'piper-dmitri',
    engine: VoiceEngine.piper,
    speakers: {0: 'Дмитрий'},
    files: [
      VoiceFile(
        'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-ru_RU-dmitri-medium-int8.tar.bz2',
        21129441,
        '7636793307f634ce54c6e65528a91a61683114f1a6635a08caf64ba6c54e6a63',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'piper-ruslan',
    engine: VoiceEngine.piper,
    speakers: {0: 'Руслан'},
    files: [
      VoiceFile(
        'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-piper-ru_RU-ruslan-medium-int8.tar.bz2',
        21127907,
        '93b9f8c7b34c1420bdc253a0ce5ab1cb6b6be2e8fa26c1f3b36c6189233c3e7e',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-irina',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Ирина'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://rhvoice.org/download/RHVoice-voice-Russian-Irina-v4.1.zip',
        12310617,
        'b2ae216cb71afe1181dcce03f5f29609f27845b1ea300528f7502f883e101013',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-victoria',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Виктория'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/victoria-rus/releases/download/4.0/data.zip',
        7420861,
        '58d63be5df1394cac5875b40480058a4d21fd9d1ae3e1a57c96905e2c040a168',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-evgeniy_rus',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Евгений'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/evgeniy-rus/releases/download/4.0/data.zip',
        9960706,
        '4b507a69c589b4e48492456d7e77addf6e5201056816c7f15af988f4242dadfb',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-pavel',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Павел'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/pavel-rus/releases/download/4.0/data.zip',
        16876533,
        'f2057544eb500cee6da784b008c221c948e838d4dcf62202f8a72bc00750a097',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-vitaliy',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Виталий'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/vitaliy-rus/releases/download/4.0/data.zip',
        5680850,
        '6ae4f9167f5a72ad91fc81e4a33f3c6788f4f4df115ed5dceeab32fbdcae183c',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-artemiy',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Артемий'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/artemiy-rus/releases/download/4.0/data.zip',
        6913570,
        '96e059f523435c560ff81aa71666f47f8cb6ed2002ae21406bc3d00ee2a049d5',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-mikhail',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Михаил'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/mikhail-rus/releases/download/4.0/data.zip',
        7993174,
        '1c82a94abc1513d086f5b6966d77369ab68c7e9abedba7d3ff9e4b27982a29a3',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-yuriy',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Юрий'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/yuriy-rus/releases/download/4.0/data.zip',
        12731144,
        'e06aa22bab7028617cdde707308d6844f0c4f6f3f1664d292d2deee09d08fef2',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-tatiana',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Татьяна'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/tatiana-rus/releases/download/4.0/data.zip',
        11130815,
        '5c6f7c69f670ab681ddf9a73f42dbef539728ddcfeea2f725ddbd25affcfd091',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-arina',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Арина'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/arina-rus/releases/download/4.0/data.zip',
        7660608,
        '5c4203fcc904ef00d6490ded2860c29576ee670745de9a91390e902391cfa267',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-aleksandr_hq',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Александр HQ'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://github.com/RHVoice/aleksandr-hq-rus/releases/download/4.0/data.zip',
        7230991,
        'ebdbf7b439eb7643b29abffdbf89a3c473a3a99e622538f93b240bddd5284eff',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-aleksandr',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Александр'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://rhvoice.org/download/RHVoice-voice-Russian-Aleksandr-v4.2.zip',
        7094832,
        '47ca014e75cc00ec3071be37c12a1e57aefd183ce7b1f6ccc6e0916cc1db6e31',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-elena',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Елена'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://rhvoice.org/download/RHVoice-voice-Russian-Elena-v4.2.zip',
        5595282,
        '738d62bb78f2835308de56a55764c975d64d73a71413f50c35db4163a0febfb1',
        unpackTo: 'voice',
      ),
    ],
  ),
  const VoicePack(
    id: 'rhvoice-anna',
    engine: VoiceEngine.rhvoice,
    speakers: {0: 'Анна'},
    files: [
      _rhvoiceRussian,
      VoiceFile(
        'https://rhvoice.org/download/RHVoice-voice-Russian-Anna-v4.1.zip',
        6245639,
        'cc4ba330b21ec17106d103ced10269e607d35bbe1e18d15147cdd0e80b3da2f4',
        unpackTo: 'voice',
      ),
    ],
  ),
];

const _silero = VoicePack(
  id: 'silero-v5',
  engine: VoiceEngine.silero,
  speakers: {
    3: 'Евгений',
    4: 'Ксения 2',
    0: 'Айдар',
    2: 'Ксения',
    1: 'Бая',
  },
  files: [
    VoiceFile(
      'https://github.com/some1-in-here/silero-tts-onnx/releases/download/v0.10.0/silero-v5_ru-onnx-48000.zip',
      162702833,
      'dd4fc7ff6798dd7bd2050a5ceb7d0eb51935fd3de797e0d482199ee2f91d5ad0',
      unpackTo: '.',
    ),
    VoiceFile(
      '$_sileroData/homodict.json',
      124296,
      '9d4a517689c091530782d1927b5e7e43932df67433018f8834ff0cb89ad357b9',
    ),
    VoiceFile(
      '$_sileroData/phrases.json',
      2394832,
      '6379869d65e6c3ef7c32f40a68cd8bf25d014c3245b0847c5bf11b42e6fbb3be',
    ),
    VoiceFile(
      '$_sileroData/tokenizer.json',
      1908270,
      'a6be3b673b38688c215a4edcca33518f6c8b472623fc3d76ec8b822823203f76',
    ),
    VoiceFile(
      '$_sileroData/ngrams.json',
      2368145,
      'c61269800cc36d69264e7a5c6fb9dacea1e96a7125284aa266731227ff0907ba',
    ),
    VoiceFile(
      '$_sileroData/exceptions.json',
      637751,
      'd69c828f741e82d18ee373d2f32adcef20a3d4fe2e1af06eb51b8f2d5fe46b6b',
    ),
  ],
  unused: ['istft_48k.onnx'],
);

const _supertonic3 = VoicePack(
  id: 'supertonic-3',
  engine: VoiceEngine.supertonic,
  speakers: {
    2: 'Женский 3',
    7: 'Мужской 3',
    6: 'Мужской 2',
    0: 'Женский 1',
    9: 'Мужской 5',
    5: 'Мужской 1',
    8: 'Мужской 4',
    1: 'Женский 2',
    3: 'Женский 4',
    4: 'Женский 5',
  },
  files: [
    VoiceFile(
      '$_supertonic/duration_predictor.int8.onnx',
      3700147,
      'c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db',
    ),
    VoiceFile(
      '$_supertonic/text_encoder.int8.onnx',
      36416150,
      'c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff',
    ),
    VoiceFile(
      '$_supertonic/tts.json',
      8253,
      '42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09',
    ),
    VoiceFile(
      '$_supertonic/unicode_indexer.bin',
      262144,
      '8402ca48e5189a8950138580b0fff64db6f072f24ac07cd54ba8b2fbb9883b30',
    ),
    VoiceFile(
      '$_supertonic/vector_estimator.int8.onnx',
      78400833,
      '20cd86fa5c6effedfda0e7cffe5b0569ca401c440a0c3a1d72bf39286c0db3fd',
    ),
    VoiceFile(
      '$_supertonic/vocoder.int8.onnx',
      25991073,
      'e923d60f53f95eb1ce235f1dc33ec56d9c057823c96fa6f8acf98f32b0da6152',
    ),
    VoiceFile(
      '$_supertonic/voice.bin',
      517168,
      '67d5209b0ee8ce6c74105ffbe12fe6a7628aea3b4ba2fcb308a4a67938a93ce8',
    ),
  ],
);
