/* Forward-declare before vpx_codec.h: bindgen/libclang otherwise records
 * vpx_codec_ctx's union pointers as the first "definition" and keeps
 * vpx_codec_{enc,dec}_cfg as opaque stubs (rust-bindgen #2691). */
struct vpx_codec_dec_cfg;
struct vpx_codec_enc_cfg;

#include <vpx/vp8.h>
#include <vpx/vp8cx.h>
#include <vpx/vp8dx.h>
#include <vpx/vpx_codec.h>
#include <vpx/vpx_decoder.h>
#include <vpx/vpx_encoder.h>
#include <vpx/vpx_frame_buffer.h>
#include <vpx/vpx_image.h>
#include <vpx/vpx_integer.h>