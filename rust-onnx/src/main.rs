mod whisper;
mod parakeet;

use anyhow::Result;
use parakeet::asr::ParakeetASR;

fn main() -> Result<()> {
    let model_dir = "parakeet-tdt-0.6b-v2";
    let audio_file = "test_audio_16k.wav"; // Use 16kHz resampled file
    
    println!("Loading audio from {}", audio_file);
    
    // Use hound to read WAV file, matching api.rs logic
    let mut reader = hound::WavReader::open(audio_file)?;
    let spec = reader.spec();
    
    println!("WAV spec: {:?}", spec);
    println!("  Sample rate: {}", spec.sample_rate);
    println!("  Bits per sample: {}", spec.bits_per_sample);
    println!("  Channels: {}", spec.channels);
    
    // Convert i16 samples to f32. Parakeet likely expects normalized float audio (-1.0 to 1.0) or similar.
    // The previous Moonshine code cast i16 to f32 directly (e.g. 5000.0).  
    // However, usually ONNX ASR models expect normalized audio. 
    // Let's check ParakeetASR implementation details or common practices. 
    // In the provided sample code:
    // let features = self.model.fbank_features(&audio, audio.len() as i64)?;
    // The preprocessor "nemo128.onnx" likely handles scaling if it's a standard NeMo preprocessor, 
    // BUT usually standard NeMo models expect normalized audio [-1, 1].
    // Let's assume normalized for now, or just try to pass raw if the previous code did.
    // Actually, looking at the previous code:
    // .map(|s| s.map(|x| x as f32))
    // It was keeping it as large floats. 
    // Let's try to normalize it to be safe, or just check what the user provided snippet assumes.
    // Snippet didn't show loading.
    // Standard audio loading for ML usually normalizes. 
    // Let's update to normalize by dividing by 32768.0 if i16.
    
    let samples: Vec<f32> = reader.samples::<i16>()
        .map(|s| s.map(|x| x as f32 / 32768.0)) // Normalize
        .collect::<std::result::Result<Vec<f32>, _>>()?;
    
    let min_val = samples.iter().fold(f32::INFINITY, |a, &b| a.min(b));
    let max_val = samples.iter().fold(f32::NEG_INFINITY, |a, &b| a.max(b));
    println!("Audio Stats: Min={}, Max={}, Len={}", min_val, max_val, samples.len());

    println!("Loading Parakeet model from {}", model_dir);
    // is_quantized=true for CPU usually, has_cuda=false for mac (or generally safe default)
    let mut parakeet = ParakeetASR::new(model_dir, true, false)?;

    println!("Inferring...");
    // infer_buffer expects &[f32]
    let result = parakeet.infer_buffer(&samples)?;
    
    // Result is ASRResult struct, let's print whatever we can
    println!("Transcription: '{}'", result.to_text());
    
    // Also print word timestamps if possible
    // result.generate_word_records(); // struct needs mut for this ? infer_buffer returns result, maybe we need to call it.
    // Checking asr.rs: ASRResult has generate_word_records(&mut self). 
    // And to_text() uses token_records. 
    // We can print tokens too.
    
    Ok(())
}
