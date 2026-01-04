use anyhow::Result;
use crate::parakeet::asr::ParakeetASR;
use std::sync::Mutex;
use flutter_rust_bridge::frb;
use once_cell::sync::Lazy;

// Global instance of the Parakeet model
static PARAKEET: Lazy<Mutex<Option<ParakeetASR>>> = Lazy::new(|| Mutex::new(None));

#[frb(sync)]
pub fn init_model(model_dir: String) -> Result<()> {
    let mut parakeet = PARAKEET.lock().unwrap();
    if parakeet.is_none() {
        // is_quantized = true (defaulting for now, adjust based on platform or pass as arg if needed)
        // has_cuda = false (defaulting for now)
        let new_parakeet = ParakeetASR::new(&model_dir, true, false)?;
        *parakeet = Some(new_parakeet);
        println!("Parakeet Model initialized from {}", model_dir);
    }
    Ok(())
}

#[frb(sync)]
pub fn release_model() -> Result<()> {
    let mut parakeet = PARAKEET.lock().unwrap();
    if parakeet.is_some() {
        *parakeet = None;
        println!("Parakeet Model released from memory");
    }
    Ok(())
}

pub fn transcribe_audio(audio_path: String) -> Result<String> {
    let mut parakeet_guard = PARAKEET.lock().unwrap();
    if let Some(parakeet) = parakeet_guard.as_mut() {
        println!("Opening audio file at: {}", audio_path);
        let mut reader = hound::WavReader::open(&audio_path).map_err(|e| anyhow::anyhow!("Failed to open WAV at {}: {}", audio_path, e))?;
        
        let spec = reader.spec();
        println!("WAV Spec: sample_rate={}, bits={}, channels={}, format={:?}", 
                 spec.sample_rate, spec.bits_per_sample, spec.channels, spec.sample_format);
        
        if spec.sample_rate != 16000 {
             return Err(anyhow::anyhow!("Expected 16000Hz audio, got {}. Please ensure recording is at 16kHz.", spec.sample_rate));
        }

        // Convert i16 samples to f32 normalized (-1.0 to 1.0)
        let samples: Vec<f32> = reader.samples::<i16>()
            .map(|s| s.map(|x| x as f32 / 32768.0))
            .collect::<std::result::Result<Vec<f32>, _>>()
            .map_err(|e| anyhow::anyhow!("Failed to decode samples: {}", e))?;

        let min_val = samples.iter().fold(f32::INFINITY, |a, &b| a.min(b));
        let max_val = samples.iter().fold(f32::NEG_INFINITY, |a, &b| a.max(b));
        println!("Input Audio Stats (Parsed in Rust): Min={}, Max={}, Len={}", min_val, max_val, samples.len());

        let result = parakeet.infer_buffer(&samples)?;

        let text = result.to_text();
        println!("Result : {:?}", text);
        Ok(text)
    } else {
        Err(anyhow::anyhow!("Model not initialized. Call init_model first."))
    }
}
