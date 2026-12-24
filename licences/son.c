/* AND TV : remet le son d'un film (Dolby, DTS, MPEG...) en AAC stéréo pour le téléphone. FFmpeg, licence LGPL 2.1. */
#include <jni.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>
#include <libavcodec/avcodec.h>
#include <libavutil/opt.h>
#include <libavutil/channel_layout.h>
#include <libswresample/swresample.h>
#define F(x) Java_fr_aliandpro_ondatv_Voix_##x
typedef struct { AVCodecContext *d, *e; AVCodecParserContext *a; SwrContext *s; AVPacket *p, *q; AVFrame *f, *g; int hz, plein, jete, multi, srcHz, premier; AVChannelLayout cl; enum AVSampleFormat fmt; int64_t entre, pts; float env, *t[2]; int tc; uint8_t *o; int on, oc, err; } Son;
static void ferme(Son *s) { if (!s) return; if (s->a) av_parser_close(s->a); avcodec_free_context(&s->d); avcodec_free_context(&s->e); swr_free(&s->s); av_packet_free(&s->p); av_packet_free(&s->q); av_frame_free(&s->f); av_frame_free(&s->g); av_channel_layout_uninit(&s->cl); free(s->t[0]); free(s->t[1]); free(s->o); free(s); }
static void sort(Son *s) {
    while (avcodec_receive_packet(s->e, s->q) >= 0) { int n = s->q->size;
        /* la première trame ne contient que l'amorce de l'encodeur */
        if (s->premier) s->premier = 0; else if (n > 0 && n < 65536) { if (s->on + n + 2 > s->oc) { int c = (s->on + n + 2) * 2; uint8_t *z = realloc(s->o, c); if (!z) { av_packet_unref(s->q); return; } s->o = z; s->oc = c; } s->o[s->on++] = n >> 8; s->o[s->on++] = n; memcpy(s->o + s->on, s->q->data, n); s->on += n; }
        av_packet_unref(s->q); } }
static void trame(Son *s) { if (av_frame_make_writable(s->g) < 0) { s->plein = 0; return; } s->g->pts = s->pts; s->pts += 1024; avcodec_send_frame(s->e, s->g); s->plein = 0; sort(s); }
static void pose(Son *s, const float *l, const float *r, int n) {
    if (s->jete > 0) { int k = s->jete < n ? s->jete : n; s->jete -= k; n -= k; if (l) { l += k; r += k; } }
    while (n > 0) { int k = 1024 - s->plein; if (k > n) k = n; float *a = (float *) s->g->data[0] + s->plein, *b = (float *) s->g->data[1] + s->plein;
        if (!l) { memset(a, 0, k * 4); memset(b, 0, k * 4); }
        else { if (s->multi) for (int i = 0; i < k; i++) { float x = l[i] * 1.2f, y = r[i] * 1.2f, m = fmaxf(fabsf(x), fabsf(y)); s->env = m > s->env ? m : s->env * 0.9998f; if (s->env > 0.92f) { float g = 0.92f / s->env; x *= g; y *= g; } a[i] = x; b[i] = y; } else { memcpy(a, l, k * 4); memcpy(b, r, k * 4); } l += k; r += k; }
        s->plein += k; s->entre += k; n -= k; if (s->plein == 1024) trame(s); } }
static void image(Son *s) { AVFrame *f = s->f; if (f->nb_samples <= 0 || f->sample_rate <= 0) return;
    if (!s->s || f->format != s->fmt || f->sample_rate != s->srcHz || av_channel_layout_compare(&s->cl, &f->ch_layout)) { swr_free(&s->s); AVChannelLayout st = AV_CHANNEL_LAYOUT_STEREO, in = {0}; if (f->ch_layout.order == AV_CHANNEL_ORDER_UNSPEC) av_channel_layout_default(&in, f->ch_layout.nb_channels); else av_channel_layout_copy(&in, &f->ch_layout);
        int k = swr_alloc_set_opts2(&s->s, &st, AV_SAMPLE_FMT_FLTP, s->hz, &in, f->format, f->sample_rate, 0, NULL); av_channel_layout_uninit(&in); if (k < 0 || swr_init(s->s) < 0) { swr_free(&s->s); s->err++; return; } s->fmt = f->format; s->srcHz = f->sample_rate; av_channel_layout_uninit(&s->cl); av_channel_layout_copy(&s->cl, &f->ch_layout); if (f->ch_layout.nb_channels > 2) s->multi = 1; }
    int m = swr_get_out_samples(s->s, f->nb_samples) + 64; if (m > s->tc) { free(s->t[0]); free(s->t[1]); s->t[0] = malloc(m * 4); s->t[1] = malloc(m * 4); s->tc = m; if (!s->t[0] || !s->t[1]) { s->tc = 0; return; } }
    int n = swr_convert(s->s, (uint8_t **) s->t, m, (const uint8_t **) f->extended_data, f->nb_samples); if (n > 0) pose(s, s->t[0], s->t[1], n); }
static void paquet(Son *s, uint8_t *b, int n) { s->p->data = b; s->p->size = n; if (avcodec_send_packet(s->d, s->p) < 0) s->err++; s->p->data = NULL; s->p->size = 0; while (avcodec_receive_frame(s->d, s->f) >= 0) { image(s); av_frame_unref(s->f); } }
static Son *ouvre(const char *nom, const uint8_t *x, int nx, int hz, int ch) {
    av_log_set_level(AV_LOG_QUIET); const AVCodec *c = avcodec_find_decoder_by_name(nom), *a = avcodec_find_encoder(AV_CODEC_ID_AAC); if (!c || !a) return NULL; Son *s = calloc(1, sizeof(Son)); if (!s) return NULL; AVChannelLayout st = AV_CHANNEL_LAYOUT_STEREO; s->hz = hz > 0 && hz % 11025 == 0 ? 44100 : 48000; s->premier = 1; s->fmt = -1; s->multi = ch > 2;
    s->d = avcodec_alloc_context3(c); s->e = avcodec_alloc_context3(a); s->p = av_packet_alloc(); s->q = av_packet_alloc(); s->f = av_frame_alloc(); s->g = av_frame_alloc(); if (!s->d || !s->e || !s->p || !s->q || !s->f || !s->g) { ferme(s); return NULL; }
    if (nx > 0) { s->d->extradata = av_mallocz(nx + AV_INPUT_BUFFER_PADDING_SIZE); if (s->d->extradata) { memcpy(s->d->extradata, x, nx); s->d->extradata_size = nx; } } s->d->sample_rate = hz; s->d->thread_count = 1; av_channel_layout_default(&s->d->ch_layout, ch > 0 ? ch : 2); if (!strncmp(nom, "pcm_", 4)) s->d->bits_per_coded_sample = !strcmp(nom, "pcm_s24le") ? 24 : 16;
    AVDictionary *o = NULL; int k = avcodec_open2(s->d, c, &o); av_dict_free(&o);
    s->e->sample_rate = s->hz; av_channel_layout_copy(&s->e->ch_layout, &st); s->e->sample_fmt = AV_SAMPLE_FMT_FLTP; s->e->bit_rate = 160000; s->e->time_base = (AVRational) {1, s->hz}; s->e->thread_count = 1; av_opt_set(s->e->priv_data, "aac_coder", "fast", 0); av_opt_set_int(s->e->priv_data, "aac_pns", 0, 0); if (k < 0 || avcodec_open2(s->e, a, NULL) < 0) { ferme(s); return NULL; }
    s->g->nb_samples = 1024; s->g->format = AV_SAMPLE_FMT_FLTP; s->g->sample_rate = s->hz; av_channel_layout_copy(&s->g->ch_layout, &st); if (av_frame_get_buffer(s->g, 0) < 0) { ferme(s); return NULL; } s->a = av_parser_init(c->id); return s; }
JNIEXPORT jlong JNICALL F(ouvre)(JNIEnv *v, jclass k, jstring n, jbyteArray x, jint hz, jint ch) { const char *z = (*v)->GetStringUTFChars(v, n, 0); if (!z) return 0; jbyte *b = x ? (*v)->GetByteArrayElements(v, x, 0) : NULL; Son *s = ouvre(z, (uint8_t *) b, b ? (*v)->GetArrayLength(v, x) : 0, hz, ch); if (b) (*v)->ReleaseByteArrayElements(v, x, b, JNI_ABORT); (*v)->ReleaseStringUTFChars(v, n, z); return (jlong) (intptr_t) s; }
JNIEXPORT jint JNICALL F(hz)(JNIEnv *v, jclass k, jlong h) { return h ? ((Son *) (intptr_t) h)->hz : 0; }
JNIEXPORT jlong JNICALL F(entre)(JNIEnv *v, jclass k, jlong h) { return h ? ((Son *) (intptr_t) h)->entre : 0; }
/* n > 0 : silence ajouté ; n < 0 : échantillons suivants jetés */
JNIEXPORT void JNICALL F(decale)(JNIEnv *v, jclass k, jlong h, jint n) { Son *s = (Son *) (intptr_t) h; if (!s) return; if (n > 0) pose(s, NULL, NULL, n); else s->jete += -n; }
/* rend les trames AAC prêtes : longueur sur deux octets, puis la trame */
JNIEXPORT jbyteArray JNICALL F(code)(JNIEnv *v, jclass k, jlong h, jbyteArray x, jint o, jint n, jboolean suite) { Son *s = (Son *) (intptr_t) h; if (!s || o < 0 || n < 0 || o + n > (*v)->GetArrayLength(v, x)) return NULL;
    uint8_t *b = malloc(n + AV_INPUT_BUFFER_PADDING_SIZE); if (!b) return NULL; (*v)->GetByteArrayRegion(v, x, o, n, (jbyte *) b); memset(b + n, 0, AV_INPUT_BUFFER_PADDING_SIZE);
    if (suite && s->a) { uint8_t *d = b; int r = n; while (r > 0) { uint8_t *z = NULL; int l = 0, u = av_parser_parse2(s->a, s->d, &z, &l, d, r, AV_NOPTS_VALUE, AV_NOPTS_VALUE, 0); if (u < 0) break; d += u; r -= u; if (l > 0) paquet(s, z, l); else if (u == 0) break; } } else if (n > 0) paquet(s, b, n);
    free(b); jbyteArray r = (*v)->NewByteArray(v, s->on); if (r) (*v)->SetByteArrayRegion(v, r, 0, s->on, (jbyte *) s->o); s->on = 0; return r; }
JNIEXPORT void JNICALL F(ferme)(JNIEnv *v, jclass k, jlong h) { ferme((Son *) (intptr_t) h); }
