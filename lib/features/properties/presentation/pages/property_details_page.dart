import '../../../../core/services/app_settings_service.dart';
import '../widgets/property_shimmer.dart';
import '../../../units/data/payment_plan.dart';
import '../../../units/data/unit_format.dart';
import '../../../units/presentation/request_call_bar.dart';
import '../../../units/presentation/unit_widgets.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/services/jeeran_meta.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/jv2.dart';
import '../../../ai_chat/scoped/ask_context.dart';
import '../../../ai_chat/scoped/ask_scope_api.dart';
import '../../../compounds/data/compound_page_data.dart';
import '../../../compounds/presentation/pages/compound_page.dart';
import '../../../developers/presentation/pages/developer_page.dart';
import '../../../explore/presentation/widgets/explore_widgets.dart';
import '../../../favorites/presentation/bloc/favorites_bloc.dart';
import '../../../search/presentation/widgets/search_widgets.dart'
    show paymentLabel;
import '../../data/models/property_model.dart';
import '../../data/property_page_data.dart';
import '../../domain/entities/property.dart';
import '../widgets/property_v2_widgets.dart';
import 'property_image_viewer_page.dart';

/// The decision screen: one scrolling page that answers what it is, what it costs, who is behind
/// it and who to call. Opened from a list item; the full record is fetched on arrival.
class PropertyDetailsPage extends StatefulWidget {
  final Property property;
  final AskScopeApi? askApi; // tests inject a fake
  final Object?
  heroTag; // the card's photo flies into the gallery when this is set (see SharedPhoto)
  const PropertyDetailsPage({
    super.key,
    required this.property,
    this.askApi,
    this.heroTag,
  });

  @override
  State<PropertyDetailsPage> createState() => _PropertyDetailsPageState();
}

class _PropertyDetailsPageState extends State<PropertyDetailsPage> {
  PropertyPageData? _data;
  bool _failed = false;
  List<Map<String, dynamic>> _similar = const [];
  late bool _saved;
  int _media = 0;
  final _pager = PageController();

  @override
  void initState() {
    super.initState();
    _saved =
        sl<FavoritesBloc>().isFavorited(widget.property.id) ||
        widget.property.isFavorited;
    _load();
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    final api = sl<ApiClient>();
    try {
      final res = await api.get(
        ApiEndpoints.propertyPageById(widget.property.id),
        headers: ApiClient.apiV2,
      );
      final raw = res.data['data'];
      if (raw is! Map<String, dynamic>) throw const FormatException();
      if (mounted) {
        setState(() {
          _data = PropertyPageData.fromJson(raw);
          _saved = _saved || _data!.isFavorited;
        });
        JeeranMeta.instance.viewed();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    // similar units are a nicety: if they fail the page is still whole
    try {
      final res = await api.get(
        ApiEndpoints.similarProperties(widget.property.id),
        queryParams: {'limit': 8},
      );
      final list = res.data['data'];
      if (mounted && list is List)
        setState(
          () => _similar = list.whereType<Map<String, dynamic>>().toList(),
        );
    } catch (_) {}
  }

  /// While the full record loads, show what the list already knew.
  PropertyPageData get _provisional {
    final p = widget.property;
    return PropertyPageData(
      id: p.id,
      title: Bi(p.titleAr, p.titleEn),
      content: const Bi('', ''),
      price: double.tryParse(p.price ?? ''),
      pricePerM2: null,
      size: double.tryParse(p.size ?? ''),
      garden: null,
      beds: p.bedrooms,
      baths: p.bathrooms,
      propertyType: p.propertyType ?? '',
      status: p.propertyStatus ?? 'for_sale',
      listingType: 'primary',
      images: p.images,
      videoUrl: null,
      floorPlan: null,
      isFeatured: p.isFeatured,
      level: const Bi('', ''),
      maintenance: const Bi('', ''),
      referenceCode: null,
      publishedAt: null,
      phase: const Bi('', ''),
      compound: null,
      developer: null,
      deliveryDate: null,
      isReady: null,
      finishing: null,
      paymentOptions: const [],
      downPaymentPercent: null,
      installmentYears: null,
      amenities: const [],
      agentName: null,
      agentMobile: p.agentMobile,
      agentWhatsapp: p.agentWhatsapp,
      agentPicture: null,
      sellerVerified: false,
      isFavorited: p.isFavorited,
      priceMin: p.priceMin,
      priceMax: p.priceMax,
      sizeMin: p.sizeMin,
      sizeMax: p.sizeMax,
      isLaunch: p.isLaunch,
      hasOffer: p.hasOffer,
      offerPct: (p.offerDiscountPercent ?? 0) > 0
          ? p.offerDiscountPercent
          : null,
      devInventory: false,
    );
  }

  bool get _ar => isArabic(context);

  void _toggleSave() {
    setState(() => _saved = !_saved);
    final id = widget.property.id;
    final offset = 72 + MediaQuery.of(context).padding.bottom + 12.0;
    if (_saved) {
      sl<FavoritesBloc>().add(AddFavoriteEvent(id));
      AppSnackbar.favoriteAdded(context, bottomMargin: offset);
    } else {
      sl<FavoritesBloc>().add(RemoveFavoriteEvent(id));
      AppSnackbar.favoriteRemoved(context, bottomMargin: offset);
    }
  }

  List<PropMedia> _mediaOf(PropertyPageData d) => [
    for (final u in d.images) PropMedia('image', u),
    if (d.videoUrl != null)
      PropMedia('video', d.images.isEmpty ? null : d.images.first),
    if (d.floorPlan != null &&
        !(d.floorPlans.isNotEmpty &&
            (d.devInventory || d.floorPlans.length > 1)))
      PropMedia('plan', d.floorPlan),
  ];

  void _openMedia(PropertyPageData d, List<PropMedia> media, int i) {
    final m = media[i];
    if (m.kind == 'video') {
      launchUrl(Uri.parse(d.videoUrl!), mode: LaunchMode.externalApplication);
      return;
    }
    final urls = [
      for (final x in media)
        if (x.kind != 'video' && x.url != null) x.url!,
    ];
    final at = urls.indexOf(m.url ?? '');
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PropertyImageViewerPage(
          images: urls,
          initialIndex: at < 0 ? 0 : at,
        ),
      ),
    );
  }

  Future<void> _call(String number) async {
    final cleaned = number.replaceAll(RegExp(r'[^\d+]'), '');
    if (cleaned.isNotEmpty) {
      await launchUrl(Uri(scheme: 'tel', path: cleaned));
      JeeranMeta.instance.contacted();
    }
  }

  /// The first WhatsApp message, naming the unit, its compound/developer and its
  /// price/size, so whoever receives it can find the exact listing (search matches
  /// the compound and developer names): "Hello, I'm interested in Villa
  /// (MAR-00010) — Marassi · Emaar Misr — EGP 18,030,440 · 165 m². Could you give
  /// me more details?"
  String _waText(PropertyPageData d) {
    final ref = d.referenceCode != null ? ' (${d.referenceCode})' : '';
    final place = [
      d.compound?.name.pick(_ar),
      d.developer?.name.pick(_ar),
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    final facts = [
      if (d.price != null) '${'unit.egp'.tr()} ${fmtFull(d.price!)}',
      if (d.size != null) 'prop.sqm_unit'.tr(args: ['${d.size!.round()}']),
    ].join(' · ');
    final subject = [
      '${d.title.pick(_ar)}$ref',
      if (place.isNotEmpty) place,
      if (facts.isNotEmpty) facts,
    ].join(' — ');
    return 'prop.wa_primary'.tr(args: [subject]);
  }

  Future<void> _whatsapp(String number, String text) async {
    final digits = number.replaceAll(RegExp(r'\D'), '');
    if (digits.isNotEmpty) {
      await launchUrl(
        Uri.parse(
          'https://wa.me/$digits${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}',
        ),
        mode: LaunchMode.externalApplication,
      );
      JeeranMeta.instance.contacted();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data ?? _provisional;
    final media = _mediaOf(d);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: JV2.bgDeep,
        body: Column(
          children: [
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  PropGallery(
                    media: media,
                    index: _media,
                    controller: _pager,
                    featured: d.isFeatured,
                    aiCover: d.coverIsAi,
                    saved: _saved,
                    onPage: (i) => setState(() => _media = i),
                    onTapMedia: (i) => _openMedia(d, media, i),
                    onSave: _toggleSave,
                    heroTag: widget.heroTag,
                    tags: (d.isLaunch || d.hasOffer)
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (d.isLaunch) ...[
                                const UnitTag.launch(),
                                const SizedBox(width: 6),
                              ],
                              if (d.hasOffer) UnitTag.offer(pct: d.offerPct),
                            ],
                          )
                        : null,
                  ),
                  if (_failed)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 36, 20, 36),
                      child: Column(
                        children: [
                          Text(
                            'prop.load_failed'.tr(),
                            style: JV2.display(context, 21),
                          ),
                          const SizedBox(height: 14),
                          JV2PrimaryButton(
                            width: 160,
                            height: 46,
                            onPressed: _load,
                            child: Text('prop.retry'.tr()),
                          ),
                        ],
                      ),
                    )
                  else
                    _body(d),
                ],
              ),
            ),
            // a primary unit is sold by the developer: Jeeran calls the buyer back; a resale unit has an owner to contact
            if (_data != null && d.listingType == 'primary')
              RequestCallBar(
                propertyId: d.id,
                price: d.price,
                // WhatsApp the unit's own contact, else Jeeran's number
                whatsapp: (d.agentWhatsapp ?? '').isNotEmpty
                    ? d.agentWhatsapp
                    : AppSettingsService.instance.contactPhone,
                whatsappText: _waText(d),
                fromPer: fromPerPeriod(
                  defaultPlan(
                    d.plans,
                    downPercent: d.downPaymentPercent,
                    years: d.installmentYears,
                  ),
                ),
              )
            else if (_data != null)
              ContactSellerBar(
                sellerName: d.agentName,
                onWhatsapp: (d.agentWhatsapp ?? '').isEmpty
                    ? null
                    : () => _whatsapp(d.agentWhatsapp!, _waText(d)),
                onCall: (d.agentMobile ?? '').isEmpty
                    ? null
                    : () => _call(d.agentMobile!),
              ),
          ],
        ),
      ),
    );
  }

  Widget _body(PropertyPageData d) {
    final loaded = _data != null;
    final nf = NumberFormat.decimalPattern(context.locale.toString());
    final location = [
      d.compound?.name.pick(_ar),
      d.phase.pick(_ar),
      d.compound?.area.pick(_ar),
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    final about = d.content.pick(_ar);
    final features = d.amenities;
    final facts = _facts(d);
    final inv = d.priceMin != null && d.priceMax != null;

    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // price + title + location
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: kPropPad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (inv)
                  ..._invHeader(d)
                else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(
                          money(context, d.price),
                          style: JV2.display(context, 32).copyWith(height: 1),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Text(
                        'explore.egp'.tr(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: JV2.gold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      // a resale price is the seller's total: no price per m²
                      if (d.pricePerM2 != null && d.listingType != 'resale')
                        'prop.per_m2'.tr(
                          args: [nf.format(d.pricePerM2!.round())],
                        ),
                      'find.st_${d.status}'.tr(),
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12.5, color: JV2.inkMute),
                  ),
                  const SizedBox(height: 13),
                  Text(d.title.pick(_ar), style: JV2.display(context, 23)),
                  if (location.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        const Icon(
                          Icons.place_outlined,
                          size: 14,
                          color: JV2.inkMute,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            location,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              color: JV2.inkSub,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          StatusChips([
            if (d.isReady == true)
              ('find.ready'.tr(), true)
            else if (d.deliveryDate != null)
              (
                'find.c_delivery_year'.tr(args: ['${d.deliveryDate!.year}']),
                false,
              ),
            if (d.finishing != null)
              ('compound.fin_${d.finishing}'.tr(), false),
            if (d.propertyType.isNotEmpty)
              ('type.${d.propertyType}'.tr(), false),
            ('prop.sale_${d.listingType}'.tr(), false),
          ]),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: kPropPad),
            child: KeyFacts([
              if (d.beds != null)
                (Icons.bed_outlined, '${d.beds}', 'prop.beds'.tr()),
              if (d.baths != null)
                (Icons.bathtub_outlined, '${d.baths}', 'prop.baths'.tr()),
              if (d.size != null)
                (
                  Icons.square_foot_rounded,
                  nf.format(d.size!.round()),
                  'prop.m2_built'.tr(),
                ),
              if (d.garden != null)
                (
                  Icons.yard_outlined,
                  nf.format(d.garden!.round()),
                  'prop.m2_garden'.tr(),
                ),
            ]),
          ),
          if (!loaded)
            const PropertyBodyShimmer()
          else ...[
            if (d.plans.isNotEmpty) ...[
              const SizedBox(height: 26),
              PlansBlock(
                plans: d.plans,
                headline: d.price,
                deliveryYear: d.deliveryDate?.year,
                downPercent: d.downPaymentPercent,
                years: d.installmentYears,
              ),
            ],
            if (about.isNotEmpty) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kPropPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PropLabel('prop.about'.tr()),
                    PropCard(
                      padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
                      child: Text(
                        about,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.58,
                          color: JV2.inkSub,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: kPropPad),
              child: AskContextCard(
                scope: AskScope(AskScopeType.property, d.id, d.title.pick(_ar)),
                api: widget.askApi,
              ),
            ),
            if (d.compound != null || d.developer != null) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kPropPad),
                child: _chain(d),
              ),
            ],
            if (features.isNotEmpty) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kPropPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PropLabel('prop.features'.tr()),
                    FeatureGrid(features),
                  ],
                ),
              ),
            ],
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kPropPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [PropLabel('prop.facts'.tr()), FactsTable(facts)],
                ),
              ),
            ],
            if (d.sourceAmenities.isNotEmpty) ...[
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kPropPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UnitSecHead(
                      'unit.amenities'.tr(),
                      meta: 'unit.amenities_meta'.tr(),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in d.sourceAmenities)
                          Container(
                            height: 32,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: JV2.surface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: JV2.line),
                            ),
                            child: Text(
                              a,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: JV2.ink,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (d.floorPlans.isNotEmpty &&
                (d.devInventory || d.floorPlans.length > 1)) ...[
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kPropPad),
                child: FloorPlansBlock(urls: d.floorPlans),
              ),
            ],
            if (d.devInventory && d.developer != null) ...[
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kPropPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    UnitSecHead('unit.whos_selling'.tr()),
                    const SizedBox(height: 12),
                    DevInventoryCard(
                      developerName: d.developer!.name.pick(_ar),
                      asOf: d.scrapedAt == null
                          ? null
                          : DateFormat(
                              'd MMM y',
                              context.locale.toString(),
                            ).format(d.scrapedAt!),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DeveloperPage(
                            developerId: d.developer!.id,
                            name: d.developer!.name.pick(_ar),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (d.agentName != null) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: kPropPad),
                child: _seller(d),
              ),
            ],
            if (_similar.isNotEmpty) ...[
              const SizedBox(height: 20),
              _similarRail(),
            ],
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: kPropPad),
              child: Text(
                _footer(d),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  color: JV2.inkMute,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Developer inventory header (design D2): where it is, the title, price and size with the model's range.
  List<Widget> _invHeader(PropertyPageData d) {
    final compound = d.compound?.name.pick(_ar) ?? '';
    final building = d.building.pick(_ar);
    final sMin = d.sizeMin ?? d.size, sMax = d.sizeMax ?? d.size;
    final published = d.scrapedAt == null
        ? null
        : DateFormat('d MMM y', context.locale.toString()).format(d.scrapedAt!);
    TextStyle small = const TextStyle(fontSize: 11.5, color: JV2.inkSub);
    return [
      if (compound.isNotEmpty)
        Text.rich(
          TextSpan(
            children: [
              if (building.isNotEmpty) TextSpan(text: '$building · '),
              TextSpan(
                text: compound,
                style: const TextStyle(
                  color: JV2.navy,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          style: const TextStyle(fontSize: 12.5, color: JV2.inkSub),
        ),
      const SizedBox(height: 8),
      Text(
        d.title.pick(_ar),
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          height: 1.3,
          letterSpacing: -0.2,
          color: JV2.ink,
        ),
      ),
      const SizedBox(height: 16),
      Container(
        key: const Key('unit-price-card'),
        decoration: BoxDecoration(
          color: JV2.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: JV2.line),
          boxShadow: JV2.shadowMd,
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 125,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'unit.price'.tr(),
                        style: const TextStyle(fontSize: 11, color: JV2.inkSub),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        d.price == null
                            ? '—'
                            : '${'unit.egp'.tr()} ${fmtFull(d.price!)}',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          color: JV2.ink,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'unit.this_model'.tr(
                          namedArgs: {
                            'range': rangeShort(d.priceMin!, d.priceMax!),
                          },
                        ),
                        style: small,
                      ),
                    ],
                  ),
                ),
              ),
              Container(width: 1, color: JV2.line),
              Expanded(
                flex: 100,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'unit.size'.tr(),
                        style: const TextStyle(fontSize: 11, color: JV2.inkSub),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sMin == null || sMax == null
                            ? '—'
                            : '${rangeNum(sMin, sMax)} ${'unit.m2'.tr()}',
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          color: JV2.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          if ((d.beds ?? 0) > 0)
                            'unit.bd'.tr(namedArgs: {'n': '${d.beds}'}),
                          if ((d.baths ?? 0) > 0)
                            'unit.ba'.tr(namedArgs: {'n': '${d.baths}'}),
                        ].join(' · '),
                        style: small,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      if (published != null) ...[
        const SizedBox(height: 8),
        Text(
          'unit.published'.tr(namedArgs: {'date': published}),
          style: const TextStyle(fontSize: 11.5, color: JV2.inkMute),
        ),
      ],
    ];
  }

  String _footer(PropertyPageData d) {
    final parts = <String>[
      if (d.referenceCode != null)
        'prop.reference'.tr(args: [d.referenceCode!]),
      if (d.publishedAt != null)
        () {
          final days = DateTime.now().difference(d.publishedAt!).inDays;
          return days <= 0
              ? 'prop.listed_today'.tr()
              : 'prop.listed_days'.plural(days);
        }(),
    ];
    return parts.join(' · ');
  }

  List<(String, String)> _facts(PropertyPageData d) {
    final nf = NumberFormat.decimalPattern(context.locale.toString());
    String m2(double v) => 'prop.sqm_unit'.tr(args: [nf.format(v.round())]);
    final payment = <String>[
      if (d.paymentOptions.isNotEmpty)
        d.paymentOptions.map(paymentLabel).join(' · '),
      // a resale states its down payment as a sum of money
      if (d.downPaymentAmount != null && d.installmentYears != null)
        'prop.down_amount_years'.tr(
          args: [
            nf.format(d.downPaymentAmount!.round()),
            '${d.installmentYears}',
          ],
        )
      else if (d.downPaymentAmount != null)
        'prop.down_amount_only'.tr(
          args: [nf.format(d.downPaymentAmount!.round())],
        )
      else if (d.downPaymentPercent != null && d.installmentYears != null)
        'prop.down_years'.tr(
          args: [_trim(d.downPaymentPercent!), '${d.installmentYears}'],
        )
      else if (d.downPaymentPercent != null)
        'prop.down_only'.tr(args: [_trim(d.downPaymentPercent!)])
      else if (d.installmentYears != null)
        'prop.years_only'.tr(args: ['${d.installmentYears}']),
    ];
    final delivery = d.isReady == true
        ? 'find.ready'.tr()
        : (d.deliveryDate == null ? null : '${d.deliveryDate!.year}');
    return [
      if (d.propertyType.isNotEmpty)
        ('prop.f_type'.tr(), 'type.${d.propertyType}'.tr()),
      if (d.building.pick(_ar).isNotEmpty)
        ('unit.d_building'.tr(), d.building.pick(_ar)),
      ('prop.f_purpose'.tr(), 'find.st_${d.status}'.tr()),
      ('prop.f_sale_type'.tr(), 'prop.sale_${d.listingType}'.tr()),
      if (d.land != null) ('prop.f_land'.tr(), m2(d.land!)),
      if (d.size != null) ('prop.f_built'.tr(), m2(d.size!)),
      if (d.hasOutdoor != null) ('prop.f_outdoor'.tr(), (d.hasOutdoor! ? 'listing.yes' : 'listing.no').tr()),
      if (d.outdoor != null) ('prop.f_outdoor_size'.tr(), m2(d.outdoor!)),
      if (d.hasGarden != null) ('prop.f_ground_garden'.tr(), (d.hasGarden! ? 'listing.yes' : 'listing.no').tr()),
      if (d.garden != null) ('prop.f_garden'.tr(), m2(d.garden!)),
      if (d.beds != null) ('prop.f_beds'.tr(), '${d.beds}'),
      if (d.baths != null) ('prop.f_baths'.tr(), '${d.baths}'),
      if (d.level.pick(_ar).isNotEmpty)
        ('prop.f_level'.tr(), d.level.pick(_ar)),
      if (d.finishing != null)
        ('prop.f_finishing'.tr(), 'compound.fin_${d.finishing}'.tr()),
      if (delivery != null) ('prop.f_delivery'.tr(), delivery),
      if (d.phase.pick(_ar).isNotEmpty)
        ('prop.f_phase'.tr(), d.phase.pick(_ar)),
      if (payment.isNotEmpty) ('prop.f_payment'.tr(), payment.join('\n')),
      if (d.maintenance.pick(_ar).isNotEmpty)
        (
          d.devInventory
              ? 'unit.d_maintenance'.tr()
              : 'prop.f_maintenance'.tr(),
          d.maintenance.pick(_ar),
        ),
    ];
  }

  String _trim(double v) => v % 1 == 0 ? '${v.toInt()}' : '$v';

  Widget _chain(PropertyPageData d) {
    final c = d.compound;
    final dev = d.developer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PropLabel('prop.part_of'.tr()),
        if (c != null)
          ChainRow(
            eyebrow: 'prop.compound'.tr(),
            leading: Photo(url: c.image, width: 40, height: 40, radius: 12),
            title: c.name.pick(_ar),
            sub: [
              if (c.unitsCount > 0) 'find.n_units'.plural(c.unitsCount),
              if (c.phasesCount > 0) 'prop.n_phases'.plural(c.phasesCount),
            ].join(' · '),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    CompoundPage(compoundId: c.id, name: c.name.pick(_ar)),
              ),
            ),
          ),
        if (c != null && dev != null) const SizedBox(height: 9),
        if (dev != null)
          ChainRow(
            eyebrow: 'prop.developer'.tr(),
            leading: Container(
              width: 40,
              height: 40,
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: JV2.line),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFF4F7FB), Color(0xFFE1E8F0)],
                ),
              ),
              child: (dev.logo ?? '').isNotEmpty
                  ? Photo(url: dev.logo, width: 40, height: 40, radius: 12)
                  : Text(
                      _initials(dev.name.pick(_ar)),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: JV2.navy,
                      ),
                    ),
            ),
            title: dev.name.pick(_ar),
            verified: dev.isVerified,
            sub: [
              if (dev.compoundsCount > 0)
                'find.n_compounds'.plural(dev.compoundsCount),
              if (dev.unitsCount > 0) 'find.n_units'.plural(dev.unitsCount),
            ].join(' · '),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => DeveloperPage(
                  developerId: dev.id,
                  name: dev.name.pick(_ar),
                ),
              ),
            ),
          ),
      ],
    );
  }

  String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    return words.take(2).map((w) => w[0]).join().toUpperCase();
  }

  Widget _seller(PropertyPageData d) {
    final name = d.agentName!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PropLabel('prop.listed_by'.tr()),
        PropCard(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      clipBehavior: Clip.antiAlias,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [JV2.navyLift, JV2.navy],
                        ),
                      ),
                      child: (d.agentPicture ?? '').isNotEmpty
                          ? Photo(
                              url: d.agentPicture,
                              width: 46,
                              height: 46,
                              radius: 15,
                            )
                          : Text(
                              _initials(name),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                    ),
                    if (d.sellerVerified)
                      Positioned(
                        bottom: -3,
                        right: -3,
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: JV2.line),
                          ),
                          child: const Icon(
                            Icons.verified_user_outlined,
                            size: 11,
                            color: JV2.success,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: JV2.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'prop.sale_${d.listingType}'.tr(),
                      style: const TextStyle(fontSize: 11.5, color: JV2.inkSub),
                    ),
                    if (d.sellerVerified) ...[
                      const SizedBox(height: 3),
                      Text(
                        'prop.verified_seller'.tr(),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: JV2.success,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _similarRail() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kPropPad),
          child: PropLabel('prop.similar'.tr()),
        ),
        SizedBox(
          height: 200,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: kPropPad),
            itemCount: _similar.length,
            separatorBuilder: (_, _) => const SizedBox(width: 11),
            itemBuilder: (_, i) {
              final raw = _similar[i];
              final images = raw['images'];
              final image =
                  images is List && images.isNotEmpty && images.first is String
                  ? images.first as String
                  : null;
              final ar = _ar;
              final title =
                  (ar ? raw['title_ar'] : raw['title_en']) as String? ??
                  (raw['title_en'] ?? raw['title_ar'] ?? '') as String;
              final project = raw['compound'] ?? raw['project'];
              final cName = project is Map
                  ? ((ar ? project['name_ar'] : project['name_en']) ??
                            project['name_en'] ??
                            project['name_ar'] ??
                            '')
                        as String
                  : '';
              final size = double.tryParse('${raw['size'] ?? ''}');
              return GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PropertyDetailsPage(
                      property: PropertyModel.fromJson(raw),
                    ),
                  ),
                ),
                child: Container(
                  width: 172,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: JV2.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: JV2.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Photo(
                        url: image,
                        height: 106,
                        width: double.infinity,
                        radius: 0,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Flexible(
                                  child: Text(
                                    money(
                                      context,
                                      double.tryParse('${raw['price'] ?? ''}'),
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: JV2.display(context, 17),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'explore.egp'.tr(),
                                  style: const TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    color: JV2.gold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: JV2.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                cName,
                                if (size != null)
                                  'prop.sqm_unit'.tr(args: ['${size.round()}']),
                              ].where((s) => s.isNotEmpty).join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: JV2.inkMute,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
