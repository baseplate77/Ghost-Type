use anyhow::Result;
use crate::whisper::Whisper;
use std::sync::Mutex;
use flutter_rust_bridge::frb;
use once_cell::sync::Lazy;

// Global instance of the Whisper model
static WHISPER: Lazy<Mutex<Option<Whisper>>> = Lazy::new(|| Mutex::new(None));

#[frb(sync)]
pub fn init_model(model_dir: String) -> Result<()> {
    let mut whisper = WHISPER.lock().unwrap();
    if whisper.is_none() {
        let new_whisper = Whisper::new(&model_dir)?;
        *whisper = Some(new_whisper);
        println!("Model initialized from {}", model_dir);
    }
    Ok(())
}

pub fn transcribe_audio(audio_path: String) -> Result<String> {
    let mut whisper_guard = WHISPER.lock().unwrap();
    if let Some(whisper) = whisper_guard.as_mut() {
        println!("Opening audio file at: {}", audio_path);
        let mut reader = hound::WavReader::open(&audio_path).map_err(|e| anyhow::anyhow!("Failed to open WAV at {}: {}", audio_path, e))?;
        
        let spec = reader.spec();
        println!("WAV Spec: sample_rate={}, bits={}, channels={}, format={:?}", 
                 spec.sample_rate, spec.bits_per_sample, spec.channels, spec.sample_format);
        
        if spec.sample_rate != 16000 {
             return Err(anyhow::anyhow!("Expected 16000Hz audio, got {}. Please ensure recording is at 16kHz.", spec.sample_rate));
        }

        // Convert i16 samples to f32 directly (keeping the large values, e.g. 5000.0)
        // This matches the "do_normalize: false" expectation.
        let samples: Vec<f32> = reader.samples::<i16>()
            .map(|s| s.map(|x| x as f32))
            .collect::<std::result::Result<Vec<f32>, _>>()
            .map_err(|e| anyhow::anyhow!("Failed to decode samples: {}", e))?;

        let min_val = samples.iter().fold(f32::INFINITY, |a, &b| a.min(b));
        let max_val = samples.iter().fold(f32::NEG_INFINITY, |a, &b| a.max(b));
        println!("Input Audio Stats (Parsed in Rust): Min={}, Max={}, Len={}", min_val, max_val, samples.len());

        let audio_len = samples.len();
        let audio_array = ndarray::Array2::from_shape_vec((1, audio_len), samples)?;
        
        let result = whisper.infer(audio_array)?;

        println!("Result : {:?}",result);
        Ok(result)
    } else {
        Err(anyhow::anyhow!("Model not initialized. Call init_model first."))
    }
}
