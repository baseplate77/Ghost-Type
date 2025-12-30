mod whisper;

use anyhow::Result;

fn main() -> Result<()> {
    let model_dir = "moonshine-merge-onnx";
    let audio_file = "test_audio_16k.wav"; // Use 16kHz resampled file
    
    println!("Loading audio from {}", audio_file);
    
    // Use hound to read WAV file, matching api.rs logic
    let mut reader = hound::WavReader::open(audio_file)?;
    let spec = reader.spec();
    
    println!("WAV spec: {:?}", spec);
    println!("  Sample rate: {}", spec.sample_rate);
    println!("  Bits per sample: {}", spec.bits_per_sample);
    println!("  Channels: {}", spec.channels);
    
    // Convert i16 samples to f32 directly (keeping integer values, e.g. 5000.0)
    let samples: Vec<f32> = reader.samples::<i16>()
        .map(|s| s.map(|x| x as f32))
        .collect::<std::result::Result<Vec<f32>, _>>()?;
    
    let min_val = samples.iter().fold(f32::INFINITY, |a, &b| a.min(b));
    let max_val = samples.iter().fold(f32::NEG_INFINITY, |a, &b| a.max(b));
    println!("Audio Stats: Min={}, Max={}, Len={}", min_val, max_val, samples.len());

    println!("Loading model from {}", model_dir);
    let mut whisper = whisper::Whisper::new(model_dir)?;

    let audio_len = samples.len();
    let audio = ndarray::Array2::from_shape_vec((1, audio_len), samples)?;

    println!("Inferring...");
    let result = whisper.infer(audio)?;
    println!("Transcription: '{}'", result);

    Ok(())
}
