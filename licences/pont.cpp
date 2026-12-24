// AND TV 18.5 : liaison directe entre la télé et le téléphone (canal de données WebRTC, chiffré DTLS). libdatachannel, MPL 2.0.
#include <jni.h>
#include <rtc/rtc.h>
#include <chrono>
#include <condition_variable>
#include <cstring>
#include <deque>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <vector>
namespace {
struct Pc { std::mutex m; std::condition_variable c; std::deque<std::string> q; int dc = -1; bool pret = false, fini = false; };
std::mutex G; std::map<int, std::shared_ptr<Pc>> T;
std::shared_ptr<Pc> de(int pc) { std::lock_guard<std::mutex> l(G); auto i = T.find(pc); return i == T.end() ? nullptr : i->second; }
void pousse(Pc *p, char k, const char *d, size_t n) { if (!p) return; std::lock_guard<std::mutex> l(p->m); if (p->q.size() > 4000) return; std::string s(1, k); s.append(d, n); p->q.push_back(std::move(s)); p->c.notify_all(); }
void RTC_API etat(int, rtcState s, void *u) { if (!u) return; char x = '0' + (int)s; pousse((Pc *)u, 'E', &x, 1); if (s == RTC_FAILED || s == RTC_CLOSED) { Pc *p = (Pc *)u; std::lock_guard<std::mutex> l(p->m); p->fini = true; p->c.notify_all(); } }
void RTC_API recolte(int, rtcGatheringState s, void *u) { if (!u) return; if (s == RTC_GATHERING_COMPLETE) { Pc *p = (Pc *)u; std::lock_guard<std::mutex> l(p->m); p->pret = true; p->c.notify_all(); } }
void RTC_API recu(int, const char *d, int n, void *u) { size_t k = n < 0 ? strlen(d) : (size_t)n; pousse((Pc *)u, 'M', d, k); }
void RTC_API ouvert(int, void *u) { pousse((Pc *)u, 'O', "", 0); }
void RTC_API ferme(int, void *u) { pousse((Pc *)u, 'F', "", 0); }
void RTC_API canal(int, int dc, void *u) { if (!u) return; Pc *p = (Pc *)u; { std::lock_guard<std::mutex> l(p->m); if (p->dc >= 0) return; p->dc = dc; } rtcSetUserPointer(dc, u); rtcSetClosedCallback(dc, ferme); rtcSetMessageCallback(dc, recu); rtcSetOpenCallback(dc, ouvert); if (rtcIsOpen(dc)) ouvert(dc, u); }
std::string txt(JNIEnv *e, jstring s) { const char *c = e->GetStringUTFChars(s, nullptr); std::string r(c ? c : ""); if (c) e->ReleaseStringUTFChars(s, c); return r; }
}
extern "C" {
JNIEXPORT jint JNICALL Java_fr_aliandpro_ondatv_Pont_nOuvre(JNIEnv *e, jclass, jstring offre, jobjectArray stun) {
    static std::once_flag f; std::call_once(f, [] { rtcInitLogger(RTC_LOG_NONE, nullptr); rtcSctpSettings s; memset(&s, 0, sizeof s); s.sendBufferSize = 1 << 20; s.recvBufferSize = 1 << 20; s.maxChunksOnQueue = 16384; rtcSetSctpSettings(&s); });
    std::vector<std::string> S; int n = e->GetArrayLength(stun); for (int i = 0; i < n; i++) S.push_back(txt(e, (jstring)e->GetObjectArrayElement(stun, i))); std::vector<const char *> P; for (auto &x : S) P.push_back(x.c_str());
    rtcConfiguration c; memset(&c, 0, sizeof c); c.iceServers = P.data(); c.iceServersCount = (int)P.size(); c.maxMessageSize = 65536; int pc = rtcCreatePeerConnection(&c); if (pc < 0) return -1; auto p = std::make_shared<Pc>(); { std::lock_guard<std::mutex> l(G); T[pc] = p; }
    rtcSetUserPointer(pc, p.get()); rtcSetStateChangeCallback(pc, etat); rtcSetGatheringStateChangeCallback(pc, recolte); rtcSetDataChannelCallback(pc, canal); if (rtcSetRemoteDescription(pc, txt(e, offre).c_str(), "offer") < 0) { { std::lock_guard<std::mutex> l(G); T.erase(pc); } rtcSetUserPointer(pc, nullptr); rtcDeletePeerConnection(pc); return -2; } return pc; }
JNIEXPORT jstring JNICALL Java_fr_aliandpro_ondatv_Pont_nLocal(JNIEnv *e, jclass, jint pc, jint ms) { auto p = de(pc); if (!p) return nullptr; { std::unique_lock<std::mutex> l(p->m); p->c.wait_for(l, std::chrono::milliseconds(ms), [&] { return p->pret || p->fini; }); } std::vector<char> b(65536); int n = rtcGetLocalDescription(pc, b.data(), (int)b.size()); return n <= 0 ? nullptr : e->NewStringUTF(b.data()); }
/* premier octet : E état, O ouvert, F fermé, M message ; null si rien */
JNIEXPORT jbyteArray JNICALL Java_fr_aliandpro_ondatv_Pont_nLit(JNIEnv *e, jclass, jint pc, jint ms) { auto p = de(pc); std::string s; if (!p) s = "F"; else { std::unique_lock<std::mutex> l(p->m); p->c.wait_for(l, std::chrono::milliseconds(ms), [&] { return !p->q.empty() || p->fini; }); if (p->q.empty()) { if (!p->fini) return nullptr; s = "F"; } else { s = std::move(p->q.front()); p->q.pop_front(); } } jbyteArray r = e->NewByteArray((jsize)s.size()); if (r) e->SetByteArrayRegion(r, 0, (jsize)s.size(), (const jbyte *)s.data()); return r; }
/* rend ce qui attend encore de partir, ou -1 */
JNIEXPORT jint JNICALL Java_fr_aliandpro_ondatv_Pont_nEcrit(JNIEnv *e, jclass, jint pc, jbyteArray b, jint n) { auto p = de(pc); int dc; if (!p) return -1; { std::lock_guard<std::mutex> l(p->m); dc = p->dc; if (p->fini) return -1; } if (dc < 0) return -1; if (n > 0) { std::vector<char> d((size_t)n); e->GetByteArrayRegion(b, 0, n, (jbyte *)d.data()); if (rtcSendMessage(dc, d.data(), n) < 0) return -1; } int r = rtcGetBufferedAmount(dc); return r < 0 ? -1 : r; }
JNIEXPORT jstring JNICALL Java_fr_aliandpro_ondatv_Pont_nVoie(JNIEnv *e, jclass, jint pc) { char a[512] = "", b[512] = ""; if (rtcGetSelectedCandidatePair(pc, a, 512, b, 512) < 0) return e->NewStringUTF(""); std::string s = std::string(a) + "\n" + b; return e->NewStringUTF(s.c_str()); }
JNIEXPORT void JNICALL Java_fr_aliandpro_ondatv_Pont_nFerme(JNIEnv *, jclass, jint pc) { auto p = de(pc); if (!p) return; int dc; { std::lock_guard<std::mutex> l(p->m); p->fini = true; dc = p->dc; p->c.notify_all(); } if (dc >= 0) rtcDeleteDataChannel(dc); rtcDeletePeerConnection(pc); { std::lock_guard<std::mutex> l(G); T.erase(pc); } }
}
