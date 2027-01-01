//
//  WaterfallShaders.metal
//  xSDR6000
//
//  Created by Douglas Adams on 10/9/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

// Maps signal intensity to color and positions successive lines in the waterfall.

#include <metal_stdlib>
using namespace metal;

// --------------------------------------------------------------------------------
// MARK: - Vertex & Fragment shaders for Waterfall draw calls
// --------------------------------------------------------------------------------

struct Intensity {                    // Intensity struct
  ushort  i;
};

struct BinValue {
  float   firstBinFrequency;
  float   binBandwidth;
};

struct Constants {
  ushort  blackLevel;
  ushort  colorGain;
  ushort  numberOfBufferLines;
  ushort  numberOfScreenLines;
  ushort  topLineIndex;
  ushort  binsPerLine;
  float   startingFrequency;
  float   endingFrequency;
};

struct VertexOutput {
  float4  coord [[ position ]];       // vertex coordinates
  float   intensity;                  // vertex intensity
};

// Instance zero draws the oldest visible row. The last instance draws the newest.
vertex VertexOutput waterfall_vertex(const device Intensity* history [[ buffer(0) ]],
                                     const device BinValue* bins [[ buffer(1) ]],
                                     constant Constants &constants [[ buffer(2) ]],
                                     constant ushort* offsets [[ buffer(3) ]],
                                     uint vertexId [[ vertex_id ]],
                                     uint line [[ instance_id ]])
{
  uint age = constants.numberOfScreenLines - 1u - line;
  uint offset = offsets[age];
  uint capacity = constants.numberOfBufferLines;
  if (offset >= capacity) return {float4(0.0, 0.0, 2.0, 1.0), 0.0};
  uint row = (constants.topLineIndex + capacity - offset) % capacity;

  const device Intensity* intensities = history + row * constants.binsPerLine;
  BinValue binValue = bins[row];
  VertexOutput v_out;
  float  xCoord;
  float  yCoord;
  float  power;
  
  float startingBin;
  float endingBin;
  float deltaX;
  
  // Unwritten history has no frequency span. Clip it before dividing by bandwidth.
  if (binValue.binBandwidth == 0.0) {
    return {float4(0.0, 0.0, 2.0, 1.0), 0.0};
  }

  startingBin = (constants.startingFrequency - binValue.firstBinFrequency) / binValue.binBandwidth;
  endingBin = (constants.endingFrequency - binValue.firstBinFrequency) / binValue.binBandwidth;
  deltaX = 1.0 / (endingBin - startingBin);

  // calculate the x coordinate & normalize to clip space
  xCoord = ((float(vertexId - startingBin) * deltaX) * 2) - 1 ;
  
  // normalize the y coordinate to clip space
  yCoord = ( ( (float(line) / float(constants.numberOfScreenLines - 1)) * 2.0) - 1.0);

  // pass the vertex & texture coordinates to the Fragment shader
  v_out.coord = float4(xCoord, yCoord, 0.0, 1.0);
  
  // Preserve brief peaks when multiple captured rows occupy one display row.
  ushort peak = intensities[vertexId].i;
  uint end = age + 1 < capacity ? offsets[age + 1] : offset + 1;
  for (uint i = offset + 1; i < end; ++i) {
    uint other = (constants.topLineIndex + capacity - i) % capacity;
    BinValue sampleBins = bins[other];
    if (sampleBins.binBandwidth == 0.0) break;
    if (sampleBins.firstBinFrequency == binValue.firstBinFrequency &&
        sampleBins.binBandwidth == binValue.binBandwidth) {
      peak = max(peak, history[other * constants.binsPerLine + vertexId].i);
    }
  }

  // is the intensity below the black level?
  if (peak < constants.blackLevel) {
    // YES, ignore it
    v_out.intensity = 0;
    
  } else {
    
    // NO, make it non-linear
    power = pow( (1.0 + float(constants.colorGain)/100.0), 4.0 );
    
    // normalize it (0 -> UInt16.max becomes 0.0 -> 1.0)
    v_out.intensity = float( (peak - constants.blackLevel) / float(65536) ) * power;
  }
  
  return v_out;
}

// Waterfall fragment shader
///
//  - Parameters:
//    - in:             VertexOutput struct
//  - Returns:          the fragment color
//
fragment float4 waterfall_fragment( VertexOutput in [[ stage_in ]],
                                   texture1d<float, access::sample> gradientTexture [[texture(0)]],
                                   sampler gradientTextureSampler [[sampler(0)]])
{
  // paint the fragment with the gradient color
  return float4( gradientTexture.sample(gradientTextureSampler, in.intensity));
}
