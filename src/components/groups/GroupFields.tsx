"use client";

import { FixedConfirmationRule } from "@/components/app/FixedConfirmationRule";
import { Field, TextArea } from "@/components/ui/Field";

export type GroupFormValues = { name: string; description: string; rulesText: string };

export function GroupFields({
  values,
  onChange,
  errors,
}: {
  values: GroupFormValues;
  onChange: (v: GroupFormValues) => void;
  errors: Record<string, string>;
}) {
  return (
    <>
      <Field label="Nome do grupo" name="name" maxLength={50} placeholder="Ex.: Os de Sempre" value={values.name} onChange={(e) => onChange({ ...values, name: e.target.value })} error={errors.name} />
      <TextArea label="Descrição" name="description" maxLength={500} placeholder="Quem é essa galera?" value={values.description} onChange={(e) => onChange({ ...values, description: e.target.value })} error={errors.description} />
      <div className="flex flex-col gap-2">
        <p className="text-sm font-medium">Regras do grupo</p>
        <FixedConfirmationRule compact />
      </div>
      <TextArea
        label="Outras regras do grupo (opcional)"
        name="rulesText"
        maxLength={2000}
        rows={4}
        placeholder="Ex.: momento especial só vale com foto do rolê. Quem chegar depois da meia-noite não pontua."
        value={values.rulesText}
        onChange={(e) => onChange({ ...values, rulesText: e.target.value })}
        error={errors.rulesText}
      />
    </>
  );
}
