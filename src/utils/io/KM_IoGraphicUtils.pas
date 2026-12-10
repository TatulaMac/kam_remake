unit KM_IoGraphicUtils;
{$I KaM_Remake.inc}
interface
uses
  KM_CommonTypes
  {$IFDEF MSWindows}, Windows {$ENDIF}
  {$IFDEF WDC}, Graphics, JPEG, PNGImage {$ENDIF} //Lazarus doesn't have JPEG library yet -> FPReadJPEG?
  {$IFDEF DARWIN}, FPImage, FPWritePNG, FPWriteJPEG, FPWriteBMP {$ENDIF}
  ;

  procedure SavePixelDataToFile(const aFilePath: string; aImageType: TKMImageType; aWidth, aHeight: Integer; var aPixelData: TKMCardinalArray);

implementation
uses
  SysUtils, KM_FileIO
{$IF DEFINED(WDC) OR DEFINED(DARWIN)}, Dialogs, KM_Log{$IFEND}
  ;


procedure SavePixelDataToFile(const aFilePath: string; aImageType: TKMImageType; aWidth, aHeight: Integer; var aPixelData: TKMCardinalArray);
{$IFDEF WDC}
var
  filePath: string;
  mkbmp: TBitmap;
  jpg: TJpegImage;
  png: TPngImage;
{$ENDIF}
{$IFDEF DARWIN}
var
  filePath: string;
  img: TFPMemoryImage;
  writer: TFPCustomImageWriter;
  I, K: Integer;
  c: Cardinal;
  col: TFPColor;
{$ENDIF}
begin
{$IFDEF WDC}
  ForceDirectories(ExtractFilePath(aFilePath));
  filePath := ChangeFileExt(aFilePath, IMAGE_TYPE_EXT[aImageType]);

  mkbmp := TBitmap.Create;
  try
    try
      mkbmp.Handle := CreateBitmap(aWidth, aHeight, 1, 32, @aPixelData[0]);

      case aImageType of
        itJpeg: begin
                  jpg := TJpegImage.Create;
                  try
                    jpg.Assign(mkbmp);
                    jpg.ProgressiveEncoding := True;
                    jpg.ProgressiveDisplay  := True;
                    jpg.Performance         := jpBestQuality;
                    jpg.CompressionQuality  := 90;
                    jpg.Compress;
                    jpg.SaveToFile(filePath);
                  finally
                    jpg.Free;
                  end;
                end;
        itPng:  begin
                  png := TPngImage.CreateBlank(COLOR_RGBALPHA, 16, aWidth, aHeight);
                  try
                    png.Assign(mkbmp);
                    png.SaveToFile(filePath);
                  finally
                    png.Free;
                  end;
                end;
        itBmp:  mkbmp.SaveToFile(filePath);
      end;
    except
      on E: Exception do
      begin
        gLog.AddTime('Error while saving image: ' + E.ClassName + ': ' + E.Message);

        ShowMessage('Error saving image. Try to reduce max image size or choose other image format');

        if FileExists(filePath) then
          KMDeleteFile(filePath);
      end;
    end;
  finally
    mkbmp.Free;
  end;
{$ENDIF}
{$IFDEF DARWIN}
  // Pixel data is BGRA (glReadPixels GL_BGRA), top row first
  ForceDirectories(ExtractFilePath(aFilePath));
  filePath := ChangeFileExt(aFilePath, IMAGE_TYPE_EXT[aImageType]);
  img := TFPMemoryImage.Create(aWidth, aHeight);
  case aImageType of
    itJpeg: begin writer := TFPWriterJPEG.Create; TFPWriterJPEG(writer).CompressionQuality := 90; end;
    itPng:  writer := TFPWriterPNG.Create;
    else    writer := TFPWriterBMP.Create;
  end;
  try
    try
      for I := 0 to aHeight - 1 do
        for K := 0 to aWidth - 1 do
        begin
          c := aPixelData[I * aWidth + K];
          col.Red   := ((c shr 16) and $FF) * $101;
          col.Green := ((c shr 8) and $FF) * $101;
          col.Blue  := (c and $FF) * $101;
          col.Alpha := alphaOpaque;
          img.Colors[K, I] := col;
        end;
      img.SaveToFile(filePath, writer);
    except
      on E: Exception do
      begin
        gLog.AddTime('Error while saving image: ' + E.ClassName + ': ' + E.Message);
        ShowMessage('Error saving image. Try to reduce max image size or choose other image format');
        if FileExists(filePath) then
          KMDeleteFile(filePath);
      end;
    end;
  finally
    writer.Free;
    img.Free;
  end;
{$ENDIF}
end;


end.
