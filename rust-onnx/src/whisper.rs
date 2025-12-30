
use anyhow::Result;
use ndarray::{s, Array2, Array3, ArrayView, Ix3};
use ort::{session::{Session, builder::GraphOptimizationLevel}, value::{Tensor, TensorValueType, DynValue}};
use std::path::Path;
use tokenizers::Tokenizer;

pub struct Whisper {
    encoder: Session,
    decoder: Session,
    tokenizer: Option<Tokenizer>,
}

impl Whisper {
    pub fn new(model_dir: &str) -> Result<Self> {
        let encoder_path = Path::new(model_dir).join("onnx/encoder_model.onnx");
        let decoder_path = Path::new(model_dir).join("onnx/decoder_model_merged.onnx");
        let tokenizer_path = Path::new(model_dir).join("tokenizer.json");

        let encoder = Session::builder()?
            .with_optimization_level(GraphOptimizationLevel::Level3)?
            .with_intra_threads(4)?
            .commit_from_file(encoder_path)?;

        let decoder = Session::builder()?
            .with_optimization_level(GraphOptimizationLevel::Level3)?
            .with_intra_threads(4)?
            .commit_from_file(decoder_path)?;

        // Debug: Print Input/Output names
        println!("Encoder Inputs: {:?}", encoder.inputs.iter().map(|i| &i.name).collect::<Vec<_>>());
        println!("Encoder Outputs: {:?}", encoder.outputs.iter().map(|i| &i.name).collect::<Vec<_>>());
        println!("Decoder Inputs: {:?}", decoder.inputs.iter().map(|i| &i.name).collect::<Vec<_>>());
        println!("Decoder Outputs: {:?}", decoder.outputs.iter().map(|i| &i.name).collect::<Vec<_>>());

        // Try load tokenizer
        let tokenizer = Tokenizer::from_file(&tokenizer_path).map_err(|e| {
            println!("Warning: Tokenizer failed to load: {}", e);
            e
        }).ok();

        Ok(Self {
            encoder,
            decoder,
            tokenizer,
        })
    }

    pub fn infer(&mut self, audio: Array2<f32>) -> Result<String> {
        // Run Encoder
        // Check audio stats
        let min_val = audio.iter().fold(f32::INFINITY, |a, &b| a.min(b));
        let max_val = audio.iter().fold(f32::NEG_INFINITY, |a, &b| a.max(b));
        let mean_val = audio.iter().sum::<f32>() / audio.len() as f32;
        println!("Audio Stats: Min={}, Max={}, Mean={}", min_val, max_val, mean_val);

        let input_tensor = Tensor::from_array(audio)?;
        
        let encoder_inputs = ort::inputs![
            "input_values" => input_tensor
        ];

        let encoder_outputs = self.encoder.run(encoder_inputs)?;
        let encoder_out_tensor = encoder_outputs[0].downcast_ref::<TensorValueType<f32>>()?;
        let (shape, data) = encoder_out_tensor.extract_tensor();
        let shape_usize: Vec<usize> = shape.iter().map(|&x| x as usize).collect();
        // println!("Encoder Output Shape: {:?}", shape_usize);
        
        // ...
        
        let encoder_hidden_state = ndarray::Array::from_shape_vec(shape_usize.clone(), data.to_vec())?;
        let encoder_hidden_state: Array3<f32> = encoder_hidden_state.into_dimensionality::<Ix3>()?;
        
        // Encoder hidden state tensor - needed for every step
        let encoder_hidden_tensor = Tensor::from_array(encoder_hidden_state)?;

        // Decoder Init
        let mut tokens = vec![1_i64]; // BOS
        let max_new_tokens = 100;

        for step in 0..max_new_tokens {
            // ... (keep existing decoder loop setup)
            let input_ids = Array2::from_shape_vec((1, tokens.len()), tokens.clone())?;
            let input_ids_tensor = Tensor::from_array(input_ids)?;
            
            let use_cache_branch = Tensor::from_array(ndarray::Array1::from_vec(vec![false]))?;

            // Construct inputs dynamically
            let mut inputs: Vec<(String, DynValue)> = vec![];
            inputs.push(("input_ids".to_string(), input_ids_tensor.into_dyn()));
            inputs.push(("encoder_hidden_states".to_string(), encoder_hidden_tensor.clone().into_dyn()));
            inputs.push(("use_cache_branch".to_string(), use_cache_branch.into_dyn()));

            // Add dummy past_key_values for 8 layers
            let dummy_past = ndarray::Array4::<f32>::from_shape_vec((1, 8, 0, 52), vec![])?;
            
            for i in 0..8 {
                inputs.push((format!("past_key_values.{}.decoder.key", i), Tensor::from_array(dummy_past.clone())?.into_dyn()));
                inputs.push((format!("past_key_values.{}.decoder.value", i), Tensor::from_array(dummy_past.clone())?.into_dyn()));
                inputs.push((format!("past_key_values.{}.encoder.key", i), Tensor::from_array(dummy_past.clone())?.into_dyn()));
                inputs.push((format!("past_key_values.{}.encoder.value", i), Tensor::from_array(dummy_past.clone())?.into_dyn()));
            }

            // Run decoder
            let decoder_outputs = self.decoder.run(inputs)?;
            let logits_tensor = decoder_outputs[0].downcast_ref::<TensorValueType<f32>>()?;
            let (l_shape, l_data) = logits_tensor.extract_tensor();
            
            let l_shape_usize: Vec<usize> = l_shape.iter().map(|&x| x as usize).collect();
            let logits = ArrayView::from_shape(l_shape_usize, l_data)?;
            let logits = logits.into_dimensionality::<Ix3>()?;
            
            // Greedy
            let seq_len = tokens.len();
            let last_token_logits = logits.slice(s![0, seq_len - 1, ..]);
            
            let mut best_token = 0;
            let mut best_score = f32::NEG_INFINITY;
            
            // Debug: Print top 5 tokens for the first step
            if step == 0 {
                let mut scores: Vec<(usize, f32)> = last_token_logits.iter().enumerate().map(|(i, &s)| (i, s)).collect();
                scores.sort_by(|a, b| b.1.partial_cmp(&a.1).unwrap());
                println!("Top 5 Predictions (Step 0): {:?}", &scores[..5.min(scores.len())]);
            }

            for (i, &score) in last_token_logits.iter().enumerate() {
                if score > best_score {
                    best_score = score;
                    best_token = i;
                }
            }
            
            let next_token = best_token as i64;
            tokens.push(next_token);
            
            if next_token == 2 { // EOS
                break;
            }
        }
        
        println!("Tokens: {:?}", tokens);
        
        if let Some(tokenizer) = &self.tokenizer {
            let text = tokenizer.decode(&tokens.iter().map(|&t| t as u32).collect::<Vec<_>>(), true)
                .map_err(|e| anyhow::anyhow!(e))?;
            return Ok(text);
        }
        Ok("Tokenizer not loaded".to_string())
    }
}
